# frozen_string_literal: true

GEM_DIR = ENV.fetch("CABRIOLET_GEM_DIR", File.expand_path("../cabriolet", __dir__))

desc "Regenerate tests/cab/*.yaml and reference-docs from the reference gem"
task :generate do
  sh "CABRIOLET_GEM_DIR=#{GEM_DIR} ruby #{File.join(__dir__, 'tools', 'generate.rb')}"
end

desc "Validate fixture byte-identity and MECE coverage"
task :validate do
  sh "ruby #{File.join(__dir__, 'tools', 'validate.rb')}"
end

desc "All validations"
task all: %i[validate]

task default: :all
