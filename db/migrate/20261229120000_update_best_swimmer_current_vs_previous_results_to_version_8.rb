# frozen_string_literal: true

# Same rows and columns as version 7, read in a single pass: a filter on swimmer_id now reaches the results before
# they are ranked (the GoggleCup ranking of a team took over 4 seconds, most of them spent ranking every swimmer).
class UpdateBestSwimmerCurrentVsPreviousResultsToVersion8 < ActiveRecord::Migration[6.1]
  def up
    update_view :best_swimmer_current_vs_previous_results, version: 8, revert_to_version: 7
  end

  def down
    execute 'DROP VIEW IF EXISTS best_swimmer_current_vs_previous_results;'
    create_view :best_swimmer_current_vs_previous_results, version: 7
  end
end
