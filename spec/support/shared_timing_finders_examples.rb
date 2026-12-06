# frozen_string_literal: true

# (Raw column updates are intentional here: they build timeless, non-disqualified rows, which validations may refuse)
# rubocop:disable Rails/SkipsModelValidations

# === Requires:
#
# - +subject+     => #search_by result called on any sibling of TimingFinders::BaseStrategy
# - +fixture_mir+ => the reference MIR for the event (can be any one of the Swimmer's MIRs)
#
shared_examples_for 'a TimingFinder strategy #search_by that can select a MIR with a non-zero timing value' do
  it 'is a MIR' do
    expect(subject).to be_an(GogglesDb::MeetingIndividualResult)
  end

  it 'selects a coherent MIR' do
    expect(subject.event_type.id).to eq(fixture_mir.event_type.id)
  end

  it 'has a positive timing' do
    expect(subject.to_timing.to_hundredths).to be_positive
  end
end

# === Requires:
#
# - +subject+ => #search_by result called on any sibling of TimingFinders::BaseStrategy
#
shared_examples_for 'a TimingFinder strategy #search_by that cannot find any related MIR row' do
  it 'is a MIR anyway (empty)' do
    expect(subject).to be_an(GogglesDb::MeetingIndividualResult)
  end

  it 'has zeroed Timing' do
    expect(subject.to_timing).to eq(Timing.new)
  end
end

# Checks that a result without a time (a "no-show": not disqualified, zeroed timing, rank 0)
# is never returned by the finder, even when it belongs to the same swimmer, event & pool type.
#
# === Requires:
#
# - +finder+           => the strategy instance (or any object responding to #search_by)
# - +fixture_mir+      => a MIR of the swimmer for the event & pool type
# - +fixture_swimmer+, +fixture_meeting+, +fixture_event_type+, +fixture_pool_type+
#
shared_examples_for 'a TimingFinder strategy #search_by that ignores timeless, non-disqualified MIRs' do
  let(:same_event_ids) do
    GogglesDb::MeetingIndividualResult.for_swimmer(fixture_swimmer)
                                      .for_event_type(fixture_event_type)
                                      .for_pool_type(fixture_pool_type)
                                      .pluck(:id)
  end
  let(:timeless_ids) { same_event_ids - [fixture_mir.id] }

  def search_result
    finder.search_by(fixture_swimmer, fixture_meeting, fixture_event_type, fixture_pool_type)
  end

  context 'when the swimmer also has timeless, non-disqualified MIRs for the same event & pool type,' do
    before do
      Prosopite.pause
      GogglesDb::MeetingIndividualResult.where(id: timeless_ids)
                                        .update_all(minutes: 0, seconds: 0, hundredths: 0, disqualified: false, rank: 0)
      fixture_mir.update_columns(minutes: 1, seconds: 23, hundredths: 45, disqualified: false, rank: 1)
    end

    after { Prosopite.resume }

    it 'has at least one timeless row to ignore (or the fixture is the only one)' do
      expect(GogglesDb::MeetingIndividualResult.where(id: timeless_ids).with_no_time.count).to eq(timeless_ids.size)
    end

    it 'never returns a timeless MIR' do
      expect(timeless_ids).not_to include(search_result.id)
    end

    it 'still returns the timed MIR' do
      expect(search_result.id).to eq(fixture_mir.id)
      expect(search_result.to_timing.to_hundredths).to be_positive
    end
  end

  context 'when all the MIRs of the swimmer for the same event & pool type are timeless and not disqualified,' do
    before do
      Prosopite.pause
      GogglesDb::MeetingIndividualResult.where(id: same_event_ids)
                                        .update_all(minutes: 0, seconds: 0, hundredths: 0, disqualified: false, rank: 0)
    end

    after { Prosopite.resume }

    it 'returns a new, empty MIR with a zeroed timing instead of a stored timeless one' do
      expect(search_result).to be_a(GogglesDb::MeetingIndividualResult)
      expect(search_result).to be_a_new_record
      expect(search_result.to_timing).to eq(Timing.new)
    end
  end
end
# rubocop:enable Rails/SkipsModelValidations
