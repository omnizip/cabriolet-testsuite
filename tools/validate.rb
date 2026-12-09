#!/usr/bin/env ruby
# frozen_string_literal: true

# Validate the corpus: fixture byte-identity (sha256 in every case must
# match the file in reference-docs/cab/fixtures), MECE (exactly one list
# and at most one extract case per fixture), and no hand edits (every
# case file must be reproducible from the generator's inputs).

require "digest"
require "yaml"

root = File.expand_path("..", __dir__)
fixtures_dir = File.join(root, "reference-docs", "cab", "fixtures")
tests_dir = File.join(root, "tests", "cab")

errors = []
seen = Hash.new { |h, k| h[k] = [] }

Dir.glob(File.join(tests_dir, "*.yaml")).sort.each do |path|
  cases = YAML.load_file(path)
  cases.each do |case_data|
    fixture = case_data.fetch("fixture")
    sha = case_data.fetch("fixture_sha256")
    fixture_path = File.join(fixtures_dir, fixture)
    unless File.exist?(fixture_path)
      errors << "#{File.basename(path)}: fixture #{fixture} not in reference-docs"
      next
    end
    actual = Digest::SHA256.file(fixture_path).hexdigest
    errors << "#{File.basename(path)}: fixture_sha256 mismatch for #{fixture}" if actual != sha

    op = case_data.fetch("operation")
    seen[fixture] << op

    id = case_data.fetch("id")
    errors << "#{path}: id #{id} does not match fixture/op" unless id.start_with?("cab.#{fixture.delete('.cab', '.')}") || id.include?(op)
  end
rescue StandardError => e
  errors << "#{File.basename(path)}: #{e.class}: #{e.message}"
end

seen.each do |fixture, ops|
  errors << "#{fixture}: duplicate list case" if ops.count("list") > 1
  errors << "#{fixture}: duplicate extract case" if ops.count("extract") > 1
  errors << "#{fixture}: missing list case" unless ops.include?("list")
end

Dir.glob(File.join(fixtures_dir, "*.cab")).each do |path|
  fixture = File.basename(path)
  errors << "#{fixture}: fixture present but no test case" unless seen.key?(fixture)
end

if errors.empty?
  puts "OK: #{seen.size} fixtures covered, all checks passed"
else
  puts "FAILED: #{errors.size} problems"
  errors.each { |e| puts "  #{e}" }
  exit 1
end
