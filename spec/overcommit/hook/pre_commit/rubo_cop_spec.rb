# frozen_string_literal: true

require 'spec_helper'

describe Overcommit::Hook::PreCommit::RuboCop do
  let(:config)  { Overcommit::ConfigurationLoader.default_configuration }
  let(:context) { double('context') }
  subject { described_class.new(config, context) }

  before do
    subject.stub(:applicable_files).and_return(%w[file1.rb file2.rb])
  end

  context 'when rubocop exits successfully' do
    let(:result) { double('result') }

    before do
      result.stub(success?: true, stderr: '', stdout: '')
      subject.stub(:execute).and_return(result)
    end

    it { should pass }

    context 'and it printed warnings to stderr' do
      before do
        result.stub(:stderr).and_return(normalize_indent(<<-MSG))
          warning: parser/current is loading parser/ruby21, which recognizes
          warning: 2.1.8-compliant syntax, but you are running 2.1.1.
          warning: please see https://github.com/whitequark/parser#compatibility-with-ruby-mri.
        MSG
      end

      it { should pass }
    end
  end

  context 'when rubocop exits unsucessfully' do
    let(:result) { double('result') }

    before do
      result.stub(success?: false, statuses: [1])
      subject.stub(:execute).and_return(result)
    end

    context 'and it reports a warning' do
      before do
        result.stub(:stdout).and_return([
          'file1.rb:1:1: W: Useless assignment to variable - my_var.',
        ].join("\n"))
        result.stub(:stderr).and_return('')
      end

      it { should warn }

      context 'and it printed warnings to stderr' do
        before do
          result.stub(:stderr).and_return(normalize_indent(<<-MSG))
            warning: parser/current is loading parser/ruby21, which recognizes
            warning: 2.1.8-compliant syntax, but you are running 2.1.1.
            warning: please see https://github.com/whitequark/parser#compatibility-with-ruby-mri.
          MSG
        end

        it { should warn }
      end
    end

    context 'and it reports an error' do
      before do
        result.stub(:stdout).and_return([
          'file1.rb:1:1: C: Missing top-level class documentation',
        ].join("\n"))
        result.stub(:stderr).and_return('')
      end

      it { should fail_hook }

      context 'and it printed warnings to stderr' do
        before do
          result.stub(:stderr).and_return(normalize_indent(<<-MSG))
            warning: parser/current is loading parser/ruby21, which recognizes
            warning: 2.1.8-compliant syntax, but you are running 2.1.1.
            warning: please see https://github.com/whitequark/parser#compatibility-with-ruby-mri.
          MSG
        end

        it { should fail_hook }
      end
    end

    context 'when a generic error message is written to stderr' do
      before do
        result.stub(:stdout).and_return('')
        result.stub(:stderr).and_return([
          'Could not find rubocop in any of the sources'
        ].join("\n"))
      end

      it { should fail_hook }
    end
  end

  context 'when rubocop reports a warning and also writes to stderr' do
    let(:offense) { 'file1.rb:1:1: W: Useless assignment to variable - my_var.' }
    let(:statuses) { [1] }

    before do
      result = Overcommit::CommandSplitter::Result.new(statuses, ["#{offense}\n"], [stderr])
      subject.stub(:execute).and_return(result)
    end

    context 'and it is the list of pending cops' do
      let(:stderr) do
        <<~MSG
          The following cops were added to RuboCop, but are not configured. Please set Enabled to either `true` or `false` in your `.rubocop.yml` file.

          Please also note that you can opt-in to new cops by default by adding this to your config:
            AllCops:
              NewCops: enable
          Gemspec/AddRuntimeDependency: # new in 1.65
            Enabled: true
          For more information: https://docs.rubocop.org/rubocop/versioning.html
        MSG
      end

      it 'reports only the offense' do
        subject.run.map(&:to_s).should == [offense]
      end

      it { should warn }
    end

    context 'and it is a notice with several lines' do
      let(:stderr) do
        <<~MSG
          Warning: Style/For does not support Foo parameter.

          Supported parameters are:

            - Enabled
        MSG
      end

      it { should warn(/does not support Foo parameter.*#{Regexp.escape(offense)}/m) }
    end

    context 'and it is a notice that does not start with "warning"' do
      let(:stderr) { "rubocop-rake extension supports plugin, specify `plugins: rubocop-rake`.\n" }

      it 'reports only warnings' do
        subject.run.map(&:type).should == [:warning, :warning]
      end
    end

    context 'and rubocop had to stop' do
      let(:statuses) { [1, 2] }
      let(:stderr) { "Configuration file not found: /repo/lib/missing.yml\n" }

      it { should fail_hook(/Configuration file not found/) }
    end

    context 'and a cop raised an exception' do
      let(:stderr) do
        <<~MSG
          An error occurred while Style/For cop was inspecting file1.rb:1:0.
          To see the complete backtrace run rubocop -d.

          1 error occurred:
          An error occurred while Style/For cop was inspecting file1.rb:1:0.
        MSG
      end

      it { should fail_hook(/An error occurred while/) }
    end
  end
end
