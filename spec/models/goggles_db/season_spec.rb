# frozen_string_literal: true

require 'rails_helper'
require 'support/shared_application_record_examples'
require 'support/shared_method_existence_examples'
require 'support/shared_filtering_scopes_examples'

module GogglesDb
  RSpec.describe Season do
    context 'when using the factory, the resulting instance' do
      subject { FactoryBot.create(:season) }

      it 'is valid' do
        expect(subject).to be_a(described_class).and be_valid
      end

      it_behaves_like(
        'having one or more required associations',
        %i[season_type edition_type timing_type federation_type]
      )

      it 'has a valid SeasonType' do
        expect(subject.season_type).to be_a(SeasonType).and be_valid
      end

      it 'has a valid EditionType' do
        expect(subject.edition_type).to be_a(EditionType).and be_valid
      end

      it 'has a valid TimingType' do
        expect(subject.timing_type).to be_a(TimingType).and be_valid
      end

      it 'has a valid FederationType' do
        expect(subject.federation_type).to be_a(FederationType).and be_valid
      end

      it_behaves_like(
        'having a list of scopes with no parameters',
        %i[by_begin_date by_end_date ongoing ended]
      )
      it_behaves_like(
        'responding to a list of class methods',
        %i[for_season_type ongoing ended ended_before for_championship_year current_championship_year]
      )
      it_behaves_like(
        'responding to a list of methods',
        %i[meetings meeting_team_scores computed_season_rankings standard_timings
           category_types badges swimmers team_affiliations teams
           ended? started? ongoing? championship_year individual_rank?]
      )
      # Presence of fields & required-ness:
      it_behaves_like(
        'having one or more required & present attributes (invalid if missing)',
        %i[header_year edition description begin_date end_date]
      )

      it_behaves_like('ApplicationRecord shared interface')
      #-- ----------------------------------------------------------------------
      #++

      describe 'self.last_season_by_type' do
        GogglesDb::SeasonType.all_masters.each do |fixture_season_type|
          context "with a #{fixture_season_type.code} season type," do
            let(:result) { described_class.last_season_by_type(fixture_season_type) }

            it 'returns a valid Season' do
              expect(result).to be_a(described_class).and be_valid
            end

            it 'belongs to the specified SeasonType' do
              expect(result.season_type_id).to eq(fixture_season_type.id)
            end
          end
        end
      end
      #-- ----------------------------------------------------------------------
      #++

      shared_examples_for 'Season date range checking methods evaluating a custom date' do |method_name, member_name|
        context 'when checking specific dates,' do
          it 'evaluates the given date returning true or false accordingly' do
            expect(subject.send(method_name, subject.end_date + 365.days)).to be true
            expect(subject.send(method_name, subject.end_date - 365.days)).to be false
          end
        end

        context 'when the subject has invalid dates,' do
          it 'returns always false' do
            subject.send(member_name, nil)
            expect(subject.send(method_name, Date.parse('2025-12-31'))).to be false
            expect(subject.send(method_name, Date.parse('1999-01-01'))).to be false
            expect(subject.send(method_name)).to be false
          end
        end
      end

      describe '#ended?' do
        it_behaves_like('Season date range checking methods evaluating a custom date', :ended?, :end_date=)

        context 'when moving or extending the subject dates,' do
          it 'evaluates the given date returning true or false accordingly' do
            subject.begin_date = Time.zone.today - 465.days
            subject.end_date = Time.zone.today - 100.days
            expect(subject.ended?).to be true

            subject.begin_date = Time.zone.today - 265.days
            subject.end_date = Time.zone.today + 100.days
            expect(subject.ended?).to be false
          end
        end
      end

      describe '#started?' do
        it_behaves_like('Season date range checking methods evaluating a custom date', :started?, :begin_date=)

        context 'when moving or extending the subject dates,' do
          it 'evaluates the given date returning true or false accordingly' do
            subject.begin_date = Time.zone.today - 200.days
            expect(subject.started?).to be true

            subject.begin_date = Time.zone.today + 100.days
            expect(subject.started?).to be false
          end
        end
      end

      describe '#ongoing?' do
        context 'when checking dates outside the season definition,' do
          it 'is always false' do
            expect(subject.ongoing?(subject.begin_date + 365.days)).to be false
            expect(subject.ongoing?(subject.begin_date - 365.days)).to be false
          end
        end

        context 'when checking dates inside the season definition,' do
          it 'is always true' do
            expect(subject.ongoing?).to be true # (Default seasons created by the factory will always be ongoing)
          end
        end

        context 'when checking a not-yet started season,' do
          it 'is always false' do
            subject.begin_date = Time.zone.today + 1.month
            expect(subject.ongoing?).to be false
          end
        end

        context 'when checking an already ended season,' do
          it 'is always false' do
            subject.end_date = Time.zone.today - 1.week
            expect(subject.ongoing?).to be false
          end
        end
      end

      describe '#championship_year' do
        it 'equals the begin year for a season starting in Sep-Dec' do
          subject.begin_date = Date.new(2024, 10, 1)
          subject.end_date = Date.new(2025, 8, 31)
          expect(subject.championship_year).to eq(2024)
        end

        it 'equals the end year for a season starting in Jun-Aug' do
          subject.begin_date = Date.new(2024, 6, 1)
          subject.end_date = Date.new(2024, 8, 31)
          expect(subject.championship_year).to eq(2024)
        end

        it 'equals the begin year minus one for a season starting in Jan-May' do
          subject.begin_date = Date.new(2025, 3, 1)
          subject.end_date = Date.new(2025, 5, 31)
          expect(subject.championship_year).to eq(2024)
        end

        it 'is nil when a boundary date is missing' do
          subject.begin_date = nil
          expect(subject.championship_year).to be_nil
          subject.begin_date = Date.new(2024, 10, 1)
          subject.end_date = nil
          expect(subject.championship_year).to be_nil
        end
      end
    end
    #-- ------------------------------------------------------------------------
    #++

    # Scopes & "virtual" scopes:
    describe 'self.for_season_type' do
      it_behaves_like('filtering scope for_<ANY_CHOSEN_FILTER>', described_class, 'for_season_type', 'season_type', GogglesDb::SeasonType.all_masters.sample)
    end

    describe 'self.ongoing' do
      context 'given existing ongoing Seasons,' do
        # The subject instance created with the factory is assumed to be ongoing by default,
        # so the result shall never be an empty relation
        let(:result) { subject.class.ongoing }

        it 'is a list of started, ongoing Seasons' do
          expect(result).to be_a(ActiveRecord::Relation)
          expect(result).to all be_a(described_class).and be_ongoing
          expect(result).to all be_a(described_class).and be_started
          expect(result.none?(&:ended?)).to be true
        end
      end
    end

    describe 'self.ended' do
      context 'given existing ended Seasons,' do
        let(:result) { subject.class.ended }

        it 'is a list of started, ended Seasons' do
          expect(result).to be_a(ActiveRecord::Relation)
          expect(result).to all be_a(described_class).and be_ended
        end
      end
    end

    describe 'self.ended_before' do
      context 'given existing Seasons ended before the limit date,' do
        let(:limit_date) { subject.class.ended.sample.end_date }
        let(:result)     { subject.class.ended_before(limit_date) }

        it 'returns a list of started, ended Seasons' do
          expect(result).to be_a(ActiveRecord::Relation)
          expect(result).to all be_a(described_class).and be_ended
        end

        it 'is an actual subset of the overall ended Seasons' do
          expect(result.count).to be < subject.class.ended.count
        end
      end

      context 'when there are no existing Seasons ended before the limit date,' do
        let(:limit_date) { subject.class.ended.by_end_date.first.end_date - 1.month }
        let(:result)     { subject.class.ended_before(limit_date) }

        it 'returns an empty relation' do
          expect(result).to be_a(ActiveRecord::Relation).and be_empty
        end
      end
    end

    describe 'self.in_range' do
      context 'when there are Seasons existing within date range,' do
        let(:from_date) { subject.class.by_begin_date.sample.begin_date - 1.month }
        let(:to_date)   { from_date + 1.year }
        let(:result)    { subject.class.in_range(from_date, to_date) }

        it 'returns a list of existing Seasons' do
          expect(result).to be_a(ActiveRecord::Relation)
          expect(result).to all be_a(described_class)
        end

        it 'is an actual subset of the overall ended Seasons' do
          expect(result.count).to be < subject.class.count
        end
      end

      context 'when there are no existing Seasons within date range,' do
        let(:from_date) { subject.class.by_begin_date.first.begin_date - 1.year }
        let(:to_date)   { from_date + 1.month }
        let(:result)    { subject.class.in_range(from_date, to_date) }

        it 'returns an empty relation' do
          expect(result).to be_a(ActiveRecord::Relation).and be_empty
        end
      end
    end
    #-- ------------------------------------------------------------------------
    #++

    describe 'self.last_season_by_type' do
      GogglesDb::SeasonType.all_masters.each do |season_type|
        context "for a valid SeasonType '#{season_type.code}' for which exists at least a Season," do
          subject { described_class.last_season_by_type(season_type) }

          it 'returns a valid instance of Season' do
            expect(subject).to be_a(described_class).and be_valid
          end
        end
      end
    end

    describe 'self.for_championship_year' do
      let(:fixture_season) { described_class.limit(100).sample }
      let(:result) { described_class.for_championship_year(fixture_season.championship_year) }

      it 'is a list of existing Seasons' do
        expect(result).to be_a(ActiveRecord::Relation)
        expect(result).to all be_a(described_class)
      end

      it 'includes only Seasons belonging to the given championship year' do
        expect(result).to include(fixture_season)
        expect(result.all? { |season| season.championship_year == fixture_season.championship_year }).to be true
      end

      it 'accepts a list of years' do
        double_result = described_class.for_championship_year(2020, 2021)
        expect(double_result).to all be_a(described_class)
        expect(double_result.all? { |season| [2020, 2021].include?(season.championship_year) }).to be true
      end

      it 'returns an empty relation when no valid year is given' do
        expect(described_class.for_championship_year).to be_empty
        expect(described_class.for_championship_year(nil)).to be_empty
      end
    end

    describe 'self.current_championship_year' do
      it 'returns a plausible Integer year' do
        expect(described_class.current_championship_year).to be_a(Integer).and be >= 2000
      end

      it 'honors the @base_year session override when set' do
        described_class.connection.execute('SET @base_year = 2033')
        expect(described_class.current_championship_year).to eq(2033)
      ensure
        described_class.connection.execute('SET @base_year = NULL')
      end

      context 'with a season_type' do
        let(:season_type) { GogglesDb::SeasonType.mas_fin }

        it 'returns the championship year of the ongoing season of that type' do
          ongoing = FactoryBot.create(:season, season_type_id: season_type.id,
                                               begin_date: Time.zone.today, end_date: Time.zone.today + 8.months)
          expect(described_class.current_championship_year(season_type)).to eq(ongoing.championship_year)
        end

        it 'falls back to the latest upcoming season of that type when none is ongoing' do
          upcoming = FactoryBot.create(:season, season_type_id: season_type.id,
                                                begin_date: Time.zone.today + 2.years,
                                                end_date: Time.zone.today + 2.years + 8.months)
          relation = described_class.for_season_type(season_type)
          allow(described_class).to receive(:for_season_type).with(season_type).and_return(relation)
          allow(relation).to receive(:ongoing).and_return(described_class.none)

          expect(described_class.current_championship_year(season_type)).to eq(upcoming.championship_year)
        end

        it 'ignores the @base_year session override' do
          ongoing = FactoryBot.create(:season, season_type_id: season_type.id,
                                               begin_date: Time.zone.today, end_date: Time.zone.today + 8.months)
          described_class.connection.execute('SET @base_year = 2033')
          expect(described_class.current_championship_year(season_type)).to eq(ongoing.championship_year)
        ensure
          described_class.connection.execute('SET @base_year = NULL')
        end
      end
    end
    #-- ------------------------------------------------------------------------
    #++

    describe '#minimal_attributes (override)' do
      subject(:result) { fixture_row.minimal_attributes }

      let(:fixture_row) { described_class.limit(200).sample }

      %w[display_label short_label].each do |method_name|
        it "includes the decorated '#{method_name}'" do
          expect(result[method_name]).to eq(fixture_row.decorate.send(method_name))
        end
      end
    end

    describe '#to_hash' do
      subject { described_class.last(100).sample }

      # Required associations:
      it_behaves_like(
        '#to_hash when the entity has any 1:1 required association with',
        %w[season_type edition_type timing_type]
      )

      # Collection associations:
      context 'when the entity contains collection associations,' do
        subject do
          category = GogglesDb::CategoryType.joins(:season).last(300).sample
          expect(category.season).to be_a(described_class).and be_valid
          category.season
        end

        it_behaves_like(
          '#to_hash when the entity has any 1:N collection association with',
          %w[category_types]
        )
      end
    end
  end
end
