# frozen_string_literal: true

require 'open3'
require 'tmpdir'
require_relative '../lib/nps_segment_report'

$failures = 0
$count = 0

def check(name, expected, actual)
  $count += 1
  return if expected == actual

  $failures += 1
  warn "FAIL #{name}: expected #{expected.inspect}, got #{actual.inspect}"
end

def raises(name, pattern)
  $count += 1
  yield
  $failures += 1
  warn "FAIL #{name}: no error raised"
rescue ArgumentError => e
  return if e.message.match?(pattern)

  $failures += 1
  warn "FAIL #{name}: message #{e.message.inspect} does not match #{pattern.inspect}"
end

N = NpsSegmentReport
ROOT = File.expand_path('..', __dir__)
BIN = File.join(ROOT, 'bin/nps-segment-report')
SAMPLE = File.join(ROOT, 'sample.csv')

# Definition: 9 and 10 promoters, 7 and 8 passives, 0 to 6 detractors.
check('category 10', :promoters, N.category(10))
check('category 9', :promoters, N.category(9))
check('category 8', :passives, N.category(8))
check('category 7', :passives, N.category(7))
check('category 6', :detractors, N.category(6))
check('category 0', :detractors, N.category(0))

# Rounding: half up, 1 decimal.
check('pct 7/15', 46.7, N.pct(7, 15))
check('pct 1/8', 12.5, N.pct(1, 8))
check('pct 1/16 rounds half up', 6.3, N.pct(1, 16))
check('pct zero total', 0.0, N.pct(0, 0))
check('nps 2/15', 13.3, N.nps(7, 5, 15))
check('nps all promoters', 100.0, N.nps(4, 0, 4))
check('nps all detractors', -100.0, N.nps(0, 4, 4))
check('nps 1 of 16 half up', 6.3, N.nps(1, 0, 16))

# The README example, counted by hand. 15 responses.
# Segment A (r01-r04: 10, 9, 8, 6): 2 promoters, 1 passive, 1 detractor of 4 -> 50.0 - 25.0 = 25.0
# Segment B (10, 10, 9, 7, 3): 3 promoters, 1 passive, 1 detractor of 5 -> 60.0 - 20.0 = 40.0
# Segment C (4, 6, 9, 7): 1 promoter, 1 passive, 2 detractors of 4 -> 25.0 - 50.0 = -25.0
# Segment D (10, 2): 1 promoter, 0 passives, 1 detractor of 2 -> 0.0
# Overall: 7 promoters, 3 passives, 5 detractors of 15 -> 46.7%, 20.0%, 33.3%; score (7 - 5) / 15 * 100 = 13.3
# (the shares shown differ by 13.4 because 46.7 and 33.3 are rounded; the score is worked from the counts).
rows = N.from_csv(File.read(SAMPLE))
check('responses', 15, rows.size)
res = N.analyze(rows, min_responses: 3)
o = res[:overall]
check('overall counts', [7, 3, 5, 15], o.values_at(:promoters, :passives, :detractors, :responses))
check('overall shares', [46.7, 20.0, 33.3], o.values_at(:promoter_share, :passive_share, :detractor_share))
check('overall score', 13.3, o[:score])
check('segment order', ['Segment B', 'Segment A', 'Segment C'], res[:segments].map { |s| s[:label] })
check('segment responses', [5, 4, 4], res[:segments].map { |s| s[:responses] })
check('segment counts', [[3, 1, 1], [2, 1, 1], [1, 1, 2]], res[:segments].map { |s| s.values_at(:promoters, :passives, :detractors) })
check('segment scores', [40.0, 25.0, -25.0], res[:segments].map { |s| s[:score] })
check('hidden', 1, res[:hidden])
check('best', { labels: ['Segment B'], score: 40.0 }, res[:best])
check('worst', { labels: ['Segment C'], score: -25.0 }, res[:worst])
check('segment D when shown', [0.0, 2], N.analyze(rows).then { |r| s = r[:segments].find { |x| x[:label] == 'Segment D' }; [s[:score], s[:responses]] })
check('default min shows all', [4, 0], N.analyze(rows).then { |r| [r[:segments].size, r[:hidden]] })
check('first spelling shown', true, N.analyze(rows)[:segments].none? { |s| s[:label] == 'segment a' })
check('case-insensitive grouping', 4, N.analyze(rows)[:segments].find { |s| s[:label] == 'Segment A' }[:responses])

# Render text.
out = N.render(res)
check('render head', true, out.start_with?("responses: 15\n\noverall      count   share\npromoters        7   46.7%\n"))
check('render score', true, out.include?("score: 13.3\n"))
check('render segment line', true, out.include?("Segment C         4         1        1          2   -25.0\n"))
check('render hidden', true, out.include?("segments hidden (fewer than 3 responses): 1\n"))
check('render best worst', true, out.end_with?("best segment: Segment B (40.0)\nworst segment: Segment C (-25.0)\n"))

# Ties for best and worst; one shown segment is both best and worst; all hidden.
t, = [N.from_csv("respondent_id,segment,score\n1,B,10\n2,A,10\n3,C,0\n4,D,0\n")]
tr = N.analyze(t)
check('tie best', { labels: %w[A B], score: 100.0 }, { labels: tr[:best][:labels].sort, score: tr[:best][:score] })
check('tie order is by name', %w[A B C D], tr[:segments].map { |s| s[:label] })
check('tie text', 'tie (A, B), 100.0 each', N.tie_text(tr[:best]))
one = N.analyze(N.from_csv("respondent_id,segment,score\n1,A,9\n2,A,3\n"))
check('single segment best is worst', [{ labels: ['A'], score: 0.0 }, { labels: ['A'], score: 0.0 }], [one[:best], one[:worst]])
none = N.analyze(rows, min_responses: 50)
check('none shown', [0, 4], [none[:segments].size, none[:hidden]])
check('none shown text', true, N.render(none).end_with?("no segment has 50 or more responses (4 hidden)\n"))

# Header spacing, case, BOM and score spacing; ids compared ignoring case.
h = N.from_csv("﻿ Respondent_ID , SEGMENT , Score \n a1 , x , 10 \n")
check('normalised', [['a1', 'x', 10]], h.map { |r| [r.id, r.segment, r.score] })

# Arguments.
check('parse path', ['f.csv', 1], N.parse_args(['f.csv']))
check('parse min', ['f.csv', 3], N.parse_args(['f.csv', '--min-responses', '3']))
raises('no file', /no CSV file/) { N.parse_args(['--min-responses', '3']) }
raises('unknown option', /unknown option --nope/) { N.parse_args(['f.csv', '--nope']) }
raises('min needs value', /--min-responses needs/) { N.parse_args(['f.csv', '--min-responses']) }
raises('min zero', /bad --min-responses "0"/) { N.parse_args(['f.csv', '--min-responses', '0']) }
raises('min text', /bad --min-responses "abc"/) { N.parse_args(['f.csv', '--min-responses', 'abc']) }
raises('min decimal', /bad --min-responses "2.5"/) { N.parse_args(['f.csv', '--min-responses', '2.5']) }
raises('two files', /unexpected extra argument/) { N.parse_args(%w[a.csv b.csv]) }

# Input errors.
raises('missing column', /missing column\(s\): score/) { N.from_csv("respondent_id,segment\na,b\n") }
raises('no rows', /no rows/) { N.from_csv("respondent_id,segment,score\n") }
raises('score 11', /row 3: bad score "11"/) { N.from_csv("respondent_id,segment,score\na,s,5\nb,s,11\n") }
raises('score negative', /row 2: bad score "-1"/) { N.from_csv("respondent_id,segment,score\na,s,-1\n") }
raises('score decimal', /row 2: bad score "7.5"/) { N.from_csv("respondent_id,segment,score\na,s,7.5\n") }
raises('score empty', /row 2: bad score ""/) { N.from_csv("respondent_id,segment,score\na,s,\n") }
raises('score text', /row 2: bad score "ten"/) { N.from_csv("respondent_id,segment,score\na,s,ten\n") }
raises('empty segment', /row 3: empty segment for respondent "b"/) { N.from_csv("respondent_id,segment,score\na,s,5\nb, ,5\n") }
raises('empty id', /row 2: empty respondent_id/) { N.from_csv("respondent_id,segment,score\n,s,5\n") }
raises('duplicate id', /row 3: duplicate respondent_id "A" \(first seen on row 2\)/) { N.from_csv("respondent_id,segment,score\na,s,5\nA,s,6\n") }

# Command line.
o, _e, st = Open3.capture3(BIN, SAMPLE, '--min-responses', '3')
check('cli ok exit', true, st.success?)
check('cli output matches render', N.render(N.analyze(rows, min_responses: 3)), o)
_o, e, st = Open3.capture3(BIN, File.join(ROOT, 'nope.csv'))
check('cli missing file exit', false, st.success?)
check('cli missing file message', true, e.start_with?('error: No such file'))
_o, e, st = Open3.capture3(BIN, SAMPLE, '--nope')
check('cli bad option exit', false, st.success?)
check('cli bad option message', true, e.start_with?('error: unknown option --nope'))
_o, e, st = Open3.capture3(BIN, SAMPLE, '--min-responses', 'x')
check('cli bad min exit', false, st.success?)
check('cli bad min message', true, e.start_with?('error: bad --min-responses "x"'))
Dir.mktmpdir do |dir|
  bad = File.join(dir, 'bad.csv')
  File.write(bad, "respondent_id,segment,score\na,s,abc\n")
  _o, e, st = Open3.capture3(BIN, bad)
  check('cli bad score exit', false, st.success?)
  check('cli bad score message', true, e.start_with?('error: row 2: bad score "abc"'))
  File.write(bad, "respondent_id,segment\na,s\n")
  _o, e, st = Open3.capture3(BIN, bad)
  check('cli missing column exit', false, st.success?)
  check('cli missing column message', true, e.start_with?('error: missing column(s): score'))
  File.write(bad, "respondent_id,segment,score\n")
  _o, e, st = Open3.capture3(BIN, bad)
  check('cli no rows exit', false, st.success?)
  check('cli no rows message', true, e.start_with?('error: no rows'))
end

puts "#{$count - $failures} of #{$count} checks passed"
exit($failures.zero? ? 0 : 1)
