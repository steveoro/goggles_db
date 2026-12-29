# frozen_string_literal: true

require 'rails_helper'

RSpec.describe GogglesDb::GogglesCup::SwimmerOptionsQuery do
  let(:team) { FactoryBot.create(:team) }
  let(:base_year) { 2024 }
  let!(:current_season) do
    FactoryBot.create(:season, season_type_id: GogglesDb::SeasonType::MAS_FIN_ID,
                               begin_date: Date.new(base_year, 9, 1),
                               end_date: Date.new(base_year + 1, 6, 30))
  end
  let!(:previous_season) do
    FactoryBot.create(:season, season_type_id: GogglesDb::SeasonType::MAS_FIN_ID,
                               begin_date: Date.new(base_year - 1, 9, 1),
                               end_date: Date.new(base_year, 6, 30))
  end
  let!(:current_affiliation) { FactoryBot.create(:team_affiliation, team: team, season: current_season) }
  let!(:previous_affiliation) { FactoryBot.create(:team_affiliation, team: team, season: previous_season) }

  def badge_for(season, affiliation, swimmer = FactoryBot.create(:swimmer))
    FactoryBot.create(:badge, team_affiliation: affiliation, season: season, team: team,
                              category_type: FactoryBot.create(:category_type, season: season),
                              swimmer: swimmer)
  end

  describe '#call' do
    subject(:options) { described_class.new(team_id: team.id, base_year: base_year).call }

    it 'includes swimmers having a badge in the current MASFIN season' do
      badge = badge_for(current_season, current_affiliation)
      expect(options.pluck(:swimmer_id)).to include(badge.swimmer_id)
    end

    it 'includes swimmers having a badge in the previous MASFIN season' do
      badge = badge_for(previous_season, previous_affiliation)
      expect(options.pluck(:swimmer_id)).to include(badge.swimmer_id)
    end

    it 'lists each swimmer only once when holding badges in both seasons' do
      swimmer = FactoryBot.create(:swimmer)
      badge_for(current_season, current_affiliation, swimmer)
      badge_for(previous_season, previous_affiliation, swimmer)
      ids = options.pluck(:swimmer_id)
      expect(ids.count(swimmer.id)).to eq(1)
    end

    it 'excludes badges for non-MASFIN seasons in the same period' do
      other_season = FactoryBot.create(:season, season_type_id: GogglesDb::SeasonType::MAS_CSI_ID,
                                                begin_date: Date.new(base_year, 9, 1),
                                                end_date: Date.new(base_year + 1, 6, 30))
      affiliation = FactoryBot.create(:team_affiliation, team: team, season: other_season)
      badge = badge_for(other_season, affiliation)
      expect(options.pluck(:swimmer_id)).not_to include(badge.swimmer_id)
    end

    it 'excludes badges of other teams' do
      other_badge = FactoryBot.create(:badge, season: current_season)
      expect(options.pluck(:swimmer_id)).not_to include(other_badge.swimmer_id)
    end

    it 'returns rows with swimmer_id, swimmer_name and swimmer_year_of_birth' do
      badge = badge_for(current_season, current_affiliation)
      row = options.find { |r| r[:swimmer_id] == badge.swimmer_id }
      expect(row[:swimmer_name]).to eq(badge.swimmer.complete_name)
      expect(row[:swimmer_year_of_birth]).to eq(badge.swimmer.year_of_birth)
    end
  end

  # The swimmers with results come from the view best_swimmer_current_vs_previous_results, which reads its base year
  # from the session variable set by the caller.
  describe '#call, for the swimmers with results in the base year of the view' do
    subject(:options) { described_class.new(team_id: team.id, base_year: view_year).call }

    let(:view_year) { 3000 }
    let(:swimmer) { FactoryBot.create(:swimmer) }

    before { GogglesDb::BestSwimmerCurrentVsPreviousResult.with_base_year(view_year) }
    after { GogglesDb::BestSwimmerCurrentVsPreviousResult.with_base_year }

    # A result of +swimmer+ for +result_team+ in a new season of championship year +year+ (25 m pool).
    # Options: seconds (30), event_type_id (11), season_type_id (MASFIN).
    def result_of(swimmer, result_team, year, **options)
      season = FactoryBot.create(:season, season_type_id: options.fetch(:season_type_id, GogglesDb::SeasonType::MAS_FIN_ID),
                                          begin_date: Date.new(year, 9, 1), end_date: Date.new(year + 1, 6, 30),
                                          header_year: "#{year}/#{year + 1}")
      meeting = FactoryBot.create(:meeting, season: season, header_date: Date.new(year, 11, 30))
      session = FactoryBot.create(:meeting_session, meeting: meeting, scheduled_date: meeting.header_date)
      program = FactoryBot.create(:meeting_program, meeting_session: session, gender_type: swimmer.gender_type,
                                                    event_type: GogglesDb::EventType.find(options.fetch(:event_type_id, 11)),
                                                    pool_type: GogglesDb::PoolType.find(1))
      FactoryBot.create(:meeting_individual_result, meeting_program: program, swimmer: swimmer, team: result_team, minutes: 0,
                                                    seconds: options.fetch(:seconds, 30), hundredths: 0, disqualified: false)
    end

    # The queries on the view run by the block.
    def view_queries(&)
      queries = []
      listener = lambda do |*args|
        payload = args.last
        queries << payload[:sql] if payload[:name] != 'SCHEMA' && payload[:sql].include?('best_swimmer_current_vs_previous_results')
      end
      ActiveSupport::Notifications.subscribed(listener, 'sql.active_record', &)
      queries
    end

    it 'lists a swimmer with a result for the team in the base year, even without a badge of the team' do
      result_of(swimmer, team, view_year)
      expect(options).to include(swimmer_id: swimmer.id, swimmer_name: swimmer.complete_name,
                                 swimmer_year_of_birth: swimmer.year_of_birth)
    end

    it 'lists a swimmer whose result for the team is in a season of another federation: the view reads them all' do
      result_of(swimmer, team, view_year, season_type_id: GogglesDb::SeasonType::MAS_CSI_ID)
      expect(options.pluck(:swimmer_id)).to include(swimmer.id)
    end

    it 'takes the year of the results from the view, whatever year is given for the badges' do
      result_of(swimmer, team, view_year)
      expect(described_class.new(team_id: team.id, base_year: view_year - 10).call.pluck(:swimmer_id)).to include(swimmer.id)
    end

    it 'follows the default year of the view when the caller has set none' do
      result_of(swimmer, team, view_year)
      GogglesDb::BestSwimmerCurrentVsPreviousResult.with_base_year
      expect(GogglesDb::Season.current_championship_year).to eq(view_year)
      expect(options.pluck(:swimmer_id)).to include(swimmer.id)
    end

    it 'lists once a swimmer with results for the team in several events' do
      result_of(swimmer, team, view_year)
      result_of(swimmer, team, view_year, event_type_id: 12)
      expect(options.pluck(:swimmer_id).count(swimmer.id)).to eq(1)
    end

    it 'leaves out a swimmer whose results of the base year are for another team' do
      result_of(swimmer, FactoryBot.create(:team), view_year)
      expect(options.pluck(:swimmer_id)).not_to include(swimmer.id)
    end

    it 'leaves out a swimmer whose results for the team are older than the base year' do
      result_of(swimmer, team, view_year - 2)
      expect(options.pluck(:swimmer_id)).not_to include(swimmer.id)
    end

    # (A view row carries the team of the best result of the year in its event.)
    it 'leaves out a swimmer whose best result of the year, in each event, was swum for another team' do
      result_of(swimmer, team, view_year, seconds: 32)
      result_of(swimmer, FactoryBot.create(:team), view_year, seconds: 31)
      expect(options.pluck(:swimmer_id)).not_to include(swimmer.id)
    end

    # (0.41.0: a filter on the team alone makes the view rank the results of every swimmer of four years.)
    it 'asks the view for the swimmers of the team by id, the filter the view applies before ranking' do
      result_of(swimmer, team, view_year)
      expect(view_queries { options }).to contain_exactly(a_string_matching(/`swimmer_id` (=|IN) /))
    end

    it 'does not read the view for a team without results in the base year' do
      result_of(swimmer, team, view_year - 2)
      expect(view_queries { options }).to be_empty
    end
  end

  describe '#smart_selected_ids_for' do
    subject(:query) { described_class.new(team_id: team.id, base_year: base_year) }

    it 'returns the ids of listed swimmers holding a badge for the secondary team' do
      badge = badge_for(current_season, current_affiliation)
      secondary_badge = FactoryBot.create(:badge, swimmer: badge.swimmer)
      expect(query.smart_selected_ids_for(secondary_badge.team_id)).to include(badge.swimmer_id)
    end

    it 'returns an empty list for a blank secondary team' do
      expect(query.smart_selected_ids_for(nil)).to eq([])
    end
  end
end
