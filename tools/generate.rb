#!/usr/bin/env ruby
# frozen_string_literal: true

# Regenerate tests/cab/*.yaml and reference-docs/cab/fixtures from the
# cabriolet reference implementation (sibling checkout by default).
#
# Every fixture becomes exactly one `list` case and — when the reference
# extracts it — exactly one `extract` case; unextractable fixtures become
# negative cases with a neutral error enum. The generator is deterministic.

require "digest"
require "fileutils"
require "tmpdir"
require "yaml"

gem_dir = ENV.fetch("CABRIOLET_GEM_DIR", File.expand_path("../../../cabriolet", __dir__))
$LOAD_PATH.unshift(File.join(gem_dir, "lib"))
require "cabriolet"

root = File.expand_path("..", __dir__)
fixtures_src = File.join(gem_dir, "spec", "fixtures", "cabextract")
fixtures_dst = File.join(root, "reference-docs", "cab", "fixtures")
tests_dir = File.join(root, "tests", "cab")

FileUtils.mkdir_p([fixtures_dst, tests_dir])

def sha256_bytes(bytes) = Digest::SHA256.hexdigest(bytes)
def sha256_file(path) = Digest::SHA256.file(path).hexdigest

# Neutral error enum (README contract).
def neutral_error(exception)
  message = exception.message.to_s
  case message
  when /Invalid CAB signature/i then "invalid_signature"
  when /Unsupported/i, /compression method/i then "unsupported_method"
  when /checksum/i then "checksum_mismatch"
  else "corrupt_data"
  end
end

# Parse + extract via the reference implementation. Returns
# [entries, files, error] where entries/files are expectation rows.
def reference_result(cab_path)
  begin
    parser = Cabriolet::CAB::Parser.new(Cabriolet::System::IOSystem.new)
    cabinet = parser.parse(cab_path)
    entries = cabinet.files.map do |f|
      name_bytes = f.filename.b
      {
        "path" => f.filename.to_s,
        "path_sha256" => sha256_bytes(name_bytes),
        "size" => Integer(f.length),
      }
    end
  rescue StandardError => e
    return [nil, nil, e]
  end

  files = nil
  error = nil
  Dir.mktmpdir("cab-ts") do |dir|
    begin
      decompressor = Cabriolet::CAB::Decompressor.new
      decompressor.salvage = false
      cabinet2 = decompressor.open(cab_path)
      decompressor.extract_all(cabinet2, dir)
      extracted = Dir.glob(File.join(dir, "**", "*")).select { |p| File.file?(p) }
      files = extracted.sort.map do |p|
        rel = p.delete_prefix("#{dir}/")
        content = File.binread(p)
        {
          "path" => rel,
          "path_sha256" => sha256_bytes(rel.b),
          "size" => content.bytesize,
          "sha256" => Digest::SHA256.hexdigest(content),
        }
      end
    rescue StandardError => e
      error = e
    end
  end
  [entries, files, error]
end

fixtures = Dir.glob(File.join(fixtures_src, "*.cab")).sort
raise "no fixtures at #{fixtures_src}" if fixtures.empty?

matrix = []
counter = Hash.new(0)

fixtures.each do |src|
  name = File.basename(src)
  FileUtils.cp(src, File.join(fixtures_dst, name))
  fixture_sha = sha256_file(File.join(fixtures_dst, name))

  entries, files, extract_error = reference_result(File.join(fixtures_dst, name))

  parse_error = nil
  begin
    Cabriolet::CAB::Parser.new(Cabriolet::System::IOSystem.new).parse(File.join(fixtures_dst, name))
  rescue StandardError => e
    parse_error = e
  end

  case_id_base = "cab.#{File.basename(name, '.cab')}"

  if parse_error
    # Negative case: the reference cannot even list this archive.
    counter["#{case_id_base}.list"] += 1
    id = format("%s.list.%04d", case_id_base, counter["#{case_id_base}.list"])
    case_data = {
      "id" => id,
      "format" => "cab",
      "fixture" => name,
      "fixture_sha256" => fixture_sha,
      "operation" => "list",
      "expect" => { "error" => neutral_error(parse_error) },
    }
    File.write(File.join(tests_dir, "#{File.basename(name, '.cab')}_list.yaml"),
               YAML.dump([case_data]))
    matrix << { "fixture" => name, "operation" => "list", "kind" => "negative",
                "error" => neutral_error(parse_error) }
    next
  end

  # list case
  counter["#{case_id_base}.list"] += 1
  list_id = format("%s.list.%04d", case_id_base, counter["#{case_id_base}.list"])
  list_case = {
    "id" => list_id,
    "format" => "cab",
    "fixture" => name,
    "fixture_sha256" => fixture_sha,
    "operation" => "list",
    "expect" => { "entries" => entries },
  }
  File.write(File.join(tests_dir, "#{File.basename(name, '.cab')}_list.yaml"),
             YAML.dump([list_case]))
  matrix << { "fixture" => name, "operation" => "list", "kind" => "canonical",
              "entries" => entries.size }

  # extract case
  if files && !files.empty?
    counter["#{case_id_base}.extract"] += 1
    extract_id = format("%s.extract.%04d", case_id_base, counter["#{case_id_base}.extract"])
    extract_case = {
      "id" => extract_id,
      "format" => "cab",
      "fixture" => name,
      "fixture_sha256" => fixture_sha,
      "operation" => "extract",
      "expect" => { "files" => files },
    }
    File.write(File.join(tests_dir, "#{File.basename(name, '.cab')}_extract.yaml"),
               YAML.dump([extract_case]))
    matrix << { "fixture" => name, "operation" => "extract", "kind" => "canonical",
                "files" => files.size }
  elsif extract_error
    # The reference cannot extract this archive: record as debt.
    matrix << { "fixture" => name, "operation" => "extract", "kind" => "debt",
                "error" => neutral_error(extract_error) }
  end
end

# Split cabinets extract only as a set; note the dependency in the matrix.
File.write(File.join(root, "coverage-matrix.json"), JSON.pretty_generate(matrix))
puts "generated #{matrix.size} cases across #{fixtures.size} fixtures"
