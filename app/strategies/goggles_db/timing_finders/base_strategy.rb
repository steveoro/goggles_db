# frozen_string_literal: true

module GogglesDb
  #
  # = TimingFinders module
  #
  # Wraps all finder strategies that can be plugged into CmdFindEntryTime by the
  # dedicated factory.
  #
  # The factory will choose & build which strategy has to be used by the command object
  # depending on the specified EntryTimeType.
  #
  module TimingFinders
    #
    # = BaseStrategy parent object
    #
    #   - version:  7-0.1.58
    #   - author:   Steve A.
    #   - build:    20210106
    #
    # Encapsulates the base interface for its siblings.
    #
    class BaseStrategy
      # Base search method for this family of Strategies.
      # Returns a scoped MIR relation, which includes only the swimmer's non-disqualified
      # results *with a positive timing*.
      #
      # A result without a time (a "no-show": not disqualified, zeroed timing, rank 0)
      # must never be suggested as an entry time, so +with_time+ is required along with
      # +qualifications+ (+valid_for_ranking+ would also exclude the +out_of_race+ rows,
      # which is a change in semantics that is not needed here).
      #
      def search_by(swimmer, _meeting, event_type, pool_type)
        GogglesDb::MeetingIndividualResult.qualifications
                                          .with_time
                                          .for_swimmer(swimmer)
                                          .for_event_type(event_type)
                                          .for_pool_type(pool_type)
      end
    end
  end
end
