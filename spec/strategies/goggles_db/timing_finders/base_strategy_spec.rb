# frozen_string_literal: true

# (Raw column updates are intentional here: they build timeless, non-disqualified rows, which validations may refuse)
# rubocop:disable Rails/SkipsModelValidations

require 'rails_helper'
require 'support/shared_method_existence_examples'

module GogglesDb
  RSpec.describe TimingFinders::BaseStrategy, type: :strategy do
    let(:fixture_swimmer) { fixture_mir.swimmer }
    let(:fixture_mir) do
      GogglesDb::MeetingIndividualResult.joins(:pool_type, :event_type)
                                        .qualifications
                                        .where(
                                          'pool_types.id': fixture_pool_type.id,
                                          'event_types.id': fixture_event_type.id
                                        ).limit(500).sample
    end
    let(:fixture_event_type) do
      GogglesDb::EventsByPoolType.eventable.individuals
                                 .for_pool_type(fixture_pool_type)
                                 .event_length_between(50, 1500)
                                 .sample
                                 .event_type
    end
    let(:fixture_pool_type) { GogglesDb::PoolType.all_eventable.sample }
    # Make sure domain is coherent with expected context:

    before do
      Prosopite.pause
      expect(fixture_pool_type).to be_a(GogglesDb::PoolType).and be_valid
      expect(fixture_event_type).to be_a(GogglesDb::EventType).and be_valid
      expect(fixture_mir).to be_a(GogglesDb::MeetingIndividualResult).and be_valid
      expect(fixture_swimmer).to be_a(GogglesDb::Swimmer).and be_valid
      Prosopite.resume
    end

    it_behaves_like('responding to a list of methods', %i[search_by])

    describe '#search_by' do
      context 'when the swimmer has a timeless, non-disqualified MIR for the same event & pool type,' do
        before do
          Prosopite.pause
          fixture_mir.update_columns(minutes: 0, seconds: 0, hundredths: 0, disqualified: false, rank: 0)
        end

        after { Prosopite.resume }

        it 'does not include it' do
          result = described_class.new.search_by(fixture_swimmer, nil, fixture_event_type, fixture_pool_type)
          expect(result.pluck(:id)).not_to include(fixture_mir.id)
          expect(result.with_no_time).to be_empty
        end
      end

      context 'when the parameters scope out existing MIRs,' do
        subject { described_class.new.search_by(fixture_swimmer, nil, fixture_event_type, fixture_pool_type) }

        it 'is a relation' do
          expect(subject).to be_an(ActiveRecord::Relation)
        end

        it 'is not empty' do
          expect(subject).not_to be_empty
        end
      end

      context 'when the parameters do not relate to any of the existing MIRs,' do
        subject { described_class.new.search_by(new_swimmer, nil, fixture_event_type, fixture_pool_type) }

        let(:new_swimmer) { FactoryBot.build(:swimmer) }

        before do
          expect(new_swimmer).to be_a(GogglesDb::Swimmer).and be_valid
        end

        it 'is a relation' do
          expect(subject).to be_an(ActiveRecord::Relation)
        end

        it 'is empty' do
          expect(subject).to be_empty
        end
      end
    end
  end
end
# rubocop:enable Rails/SkipsModelValidations
