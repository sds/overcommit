# frozen_string_literal: true

module Overcommit::Hook::PreCommit
  # Runs `rubocop` against any modified Ruby files.
  #
  # @see http://batsov.com/rubocop/
  class RuboCop < Base
    # Printed on every run while `AllCops: NewCops` is not set, with two lines
    # for each cop that was added since RuboCop 1.0.
    PENDING_COPS_NOTICE =
      /^The following cops were added to RuboCop.*\n(?:.*\n)*?For more information: .*\n?/.freeze

    COP_MESSAGE_TYPE_CATEGORIZER = lambda do |type|
      type.include?('W') ? :warning : :error
    end

    def run
      result = execute(command, args: applicable_files)
      return :pass if result.success?

      stderr = result.stderr.gsub(PENDING_COPS_NOTICE, '').strip
      return [:fail, stderr] if result.stdout.empty?

      cop_messages = extract_messages(
        result.stdout.split("\n"),
        /^(?<file>(?:\w:)?[^:]+):(?<line>\d+):[^ ]+ (?<type>[^ ]+)/,
        COP_MESSAGE_TYPE_CATEGORIZER,
      )
      return cop_messages if stderr.empty?

      # Notices about the configuration can have any number of lines in any form,
      # so the text is not parsed.
      type = inspection_failed?(result) ? :error : :warning
      [Overcommit::Hook::Message.new(type, nil, nil, stderr)] + cop_messages
    end

    private

    # RuboCop exits with 1 if it found offenses and with 2 if it had to stop. It
    # also exits with 1 if a cop raised an exception.
    def inspection_failed?(result)
      (result.statuses - [0, 1]).any? ||
        result.stderr.match?(/^An error occurred while /)
    end
  end
end
