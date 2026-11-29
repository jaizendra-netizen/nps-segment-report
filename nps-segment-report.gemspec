# frozen_string_literal: true

Gem::Specification.new do |s|
  s.name = 'nps-segment-report'
  s.version = '1.0.0'
  s.summary = 'Split 0 to 10 survey scores into promoters, passives and detractors and show the score per segment'
  s.description = 'Ruby CLI and library: from a CSV of respondent, segment and a 0 to 10 score, count promoters (9 and 10), passives (7 and 8) and detractors (0 to 6), and show the score (promoter share minus detractor share) overall and per segment, hiding segments with too few responses. Offline.'
  s.authors = ['OneGTMLab']
  s.homepage = 'https://www.onegtmlab.dev/tool-directory/crm/hubspot'
  s.license = 'MIT'
  s.required_ruby_version = '>= 2.7'
  s.files = Dir['lib/**/*.rb', 'bin/*', 'README.md', 'LICENSE']
  s.bindir = 'bin'
  s.executables = ['nps-segment-report']
  s.add_dependency 'csv'
  s.metadata = {
    'source_code_uri' => 'https://github.com/jaizendra-netizen/nps-segment-report'
  }
end
