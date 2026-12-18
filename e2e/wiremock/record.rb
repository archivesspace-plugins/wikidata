# Refreshes the WireMock stubs of the e2e suite from the live Wikidata SPARQL endpoint.
# From the plugin root: ruby e2e/wiremock/record.rb [QID...]
require 'json'
require 'net/http'
$LOAD_PATH.unshift(File.expand_path('../../frontend/spec/stubs', __dir__))
require_relative '../../frontend/models/wikidata_searcher'

QIDS = ARGV.empty? ? %w[Q42 Q937 Q7186] : ARGV
DIR = __dir__

QIDS.each do |qid|
  uri = URI(WikidataSearcher::SPARQL_ENDPOINT)
  uri.query = URI.encode_www_form(query: WikidataSparqlQuery.query_for(qid), format: 'json')
  response = Net::HTTP.get_response(uri, 'User-Agent' => WikidataSearcher::USER_AGENT)
  raise "#{qid}: #{response.code}" unless response.is_a?(Net::HTTPSuccess)

  body = "sparql-#{qid.downcase}.json"
  File.write(File.join(DIR, '__files', body), JSON.pretty_generate(JSON.parse(response.body)) + "\n")
  mapping = {
    name: "Wikidata SPARQL - #{qid}",
    request: {
      method: 'GET',
      urlPath: '/sparql',
      queryParameters: { query: { matches: "(?s).*wd:#{qid}\\b.*" } }
    },
    response: {
      status: 200,
      headers: { 'Content-Type' => 'application/sparql-results+json; charset=utf-8' },
      bodyFileName: body
    }
  }
  File.write(File.join(DIR, 'mappings', "sparql-#{qid.downcase}.json"), JSON.pretty_generate(mapping) + "\n")
  puts "#{qid}: #{JSON.parse(response.body)['results']['bindings'].size} bindings"
end
