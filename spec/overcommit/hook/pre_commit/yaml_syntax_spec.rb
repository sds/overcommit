# frozen_string_literal: true

require 'spec_helper'

describe Overcommit::Hook::PreCommit::YamlSyntax do
  let(:config)  { Overcommit::ConfigurationLoader.default_configuration }
  let(:context) { double('context') }
  subject { described_class.new(config, context) }
  let(:staged_file) { 'file1.yml' }

  before do
    subject.stub(:applicable_files).and_return([staged_file])
  end

  context 'when YAML files have no errors' do
    before do
      YAML.stub(:load_file)
    end

    it { should pass }
  end

  context 'when YAML file has errors' do
    before do
      YAML.stub(:load_file).
        with(staged_file, { permitted_classes: [Regexp, Symbol], aliases: true }).
        and_raise(ArgumentError)
      YAML.stub(:load_file).with(staged_file).and_raise(ArgumentError)
    end

    it { should fail_hook }
  end

  it 'accepts the regular expressions used by line-aware command hooks' do
    directory do
      File.write(staged_file, { 'message_pattern' => /(?<file>.+):/ }.to_yaml)
      expect(subject).to pass
    end
  end

  it 'reports every file with a syntax error' do
    subject.stub(:applicable_files).and_return(%w[bad1.yml good.yml bad2.yml])

    directory do
      File.write('bad1.yml', "key: [1, 2\n")
      File.write('good.yml', "key: [1, 2]\n")
      File.write('bad2.yml', "key: \"value\n")

      messages = subject.run
      expect(messages.map(&:type)).to eq([:error, :error])
      expect(messages.map(&:file)).to eq(%w[bad1.yml bad2.yml])
      expect(messages.map(&:content)).to match([/bad1\.yml.*line 1/, /bad2\.yml.*line/])
    end
  end

  it 'continues to reject arbitrary Ruby objects' do
    directory do
      File.write(staged_file, "--- !ruby/object:Object {}\n")
      expect(subject).to fail_hook
    end
  end
end
