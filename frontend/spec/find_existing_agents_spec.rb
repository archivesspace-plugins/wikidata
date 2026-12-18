require_relative 'spec_helper'
$LOAD_PATH.unshift(MODELS_DIR)
require_searcher

# Minimal stand-ins so the controller loads outside the ArchivesSpace frontend.
unless defined?(ApplicationController)
  class ApplicationController
    def self.set_access_control(*); end
  end
end

unless defined?(JSONModel::HTTP)
  module JSONModel
    module HTTP
      class << self
        attr_accessor :responder
        def calls
          @calls ||= []
        end

        def get_json(uri, params = {})
          calls << [uri, params]
          responder ? responder.call(uri, params) : nil
        end
      end
    end
  end
end

require File.expand_path('../../controllers/wikidata_controller', __FILE__)

# Duplicate detection must use the repository-scoped search: the global /search
# endpoint needs view_all_records, so non-admins got AccessDeniedException.
class FindExistingAgentsTest < Minitest::Test

  def setup
    JSONModel::HTTP.calls.clear
    JSONModel::HTTP.responder = nil
    @controller = WikidataController.new
    @controller.define_singleton_method(:session) { { repo_id: 2 } }
  end

  def find(qids)
    @controller.send(:find_existing_agents, qids)
  end

  def hits(*results)
    { 'total_hits' => results.length, 'results' => results }
  end

  def test_searches_the_current_repository
    find(%w[Q42])

    uri, params = JSONModel::HTTP.calls.first
    assert_equal '/repositories/2/search', uri
    assert_equal 'authority_id:Q42', params['q']
    assert_equal %w[agent_person agent_family agent_corporate_entity], params['type[]']
  end

  def test_never_uses_the_global_search_endpoint
    find(%w[Q1 Q2])

    assert_equal 2, JSONModel::HTTP.calls.length
    refute JSONModel::HTTP.calls.any? { |uri, _| uri == '/search' }
  end

  def test_returns_the_first_hit_per_qid
    JSONModel::HTTP.responder = lambda do |_uri, params|
      if params['q'] == 'authority_id:Q42'
        hits({ 'uri' => '/agents/people/7', 'title' => 'Adams, Douglas' },
             { 'uri' => '/agents/people/8', 'title' => 'Other' })
      else
        hits
      end
    end

    assert_equal [{ 'qid' => 'Q42', 'uri' => '/agents/people/7', 'title' => 'Adams, Douglas' }],
                 find(%w[Q42 Q937])
  end

  def test_normalises_and_skips_invalid_qids
    find(['42', ' q937 ', 'Qabc'])

    assert_equal %w[authority_id:Q42 authority_id:Q937], JSONModel::HTTP.calls.map { |_, p| p['q'] }
  end
end
