# frozen_string_literal: true

require 'csv'

# Net promoter style score per segment, from the 0 to 10 scores YOU collected.
# Fixed definition: promoters score 9 or 10, passives 7 or 8, detractors 0 to 6.
# Score = promoter share minus detractor share, in percentage points, computed from the exact counts (not from rounded shares).
module NpsSegmentReport
  Row = Struct.new(:id, :segment, :score, keyword_init: true)

  # Percentage of n in d, rounded half up to 1 decimal. 0.0 when d is 0.
  def self.pct(n, d)
    return 0.0 if d.zero?

    Rational(n * 100, d).round(1).to_f
  end

  def self.category(score)
    if score >= 9 then :promoters
    elsif score >= 7 then :passives
    else :detractors
    end
  end

  # (promoters - detractors) / responses * 100, rounded half up to 1 decimal.
  def self.nps(promoters, detractors, total)
    return 0.0 if total.zero?

    Rational((promoters - detractors) * 100, total).round(1).to_f
  end

  def self.parse_score(raw, line)
    s = raw.to_s.strip
    raise ArgumentError, "row #{line}: bad score #{s.inspect}, expected a whole number from 0 to 10" unless s.match?(/\A\d+\z/) && s.to_i <= 10

    s.to_i
  end

  def self.from_csv(text)
    table = CSV.parse(text.sub(/\A﻿/, ''), headers: true, header_converters: ->(h) { h.to_s.strip.downcase })
    missing = %w[respondent_id segment score] - table.headers.compact
    raise ArgumentError, "missing column(s): #{missing.join(', ')}" unless missing.empty?
    raise ArgumentError, 'no rows in the CSV' if table.empty?

    seen = {}
    rows = []
    table.each_with_index do |r, i|
      line = i + 2
      id = r['respondent_id'].to_s.strip
      segment = r['segment'].to_s.strip
      raise ArgumentError, "row #{line}: empty respondent_id" if id.empty?
      raise ArgumentError, "row #{line}: empty segment for respondent #{id.inspect}" if segment.empty?
      raise ArgumentError, "row #{line}: duplicate respondent_id #{id.inspect} (first seen on row #{seen[id.downcase]})" if seen.key?(id.downcase)

      seen[id.downcase] = line
      rows << Row.new(id: id, segment: segment, score: parse_score(r['score'], line))
    end
    rows
  end

  def self.counts(rows)
    c = { promoters: 0, passives: 0, detractors: 0 }
    rows.each { |r| c[category(r.score)] += 1 }
    c.merge(responses: rows.size)
  end

  def self.summarise(rows)
    c = counts(rows)
    c.merge(promoter_share: pct(c[:promoters], c[:responses]), passive_share: pct(c[:passives], c[:responses]),
            detractor_share: pct(c[:detractors], c[:responses]), score: nps(c[:promoters], c[:detractors], c[:responses]))
  end

  # Segments are grouped ignoring case; the first spelling seen is shown. Segments with fewer than min_responses are hidden.
  def self.analyze(rows, min_responses: 1)
    groups = {}
    rows.each do |r|
      g = (groups[r.segment.downcase] ||= { label: r.segment, rows: [] })
      g[:rows] << r
    end
    all = groups.values.map { |g| { label: g[:label] }.merge(summarise(g[:rows])) }
    shown = all.select { |s| s[:responses] >= min_responses }
    shown.sort_by! { |s| [-s[:score], s[:label].downcase, s[:label]] }
    {
      overall: summarise(rows), min_responses: min_responses, segments: shown, hidden: all.size - shown.size,
      total_segments: all.size,
      best: tied(shown, shown.map { |s| s[:score] }.max), worst: tied(shown, shown.map { |s| s[:score] }.min)
    }
  end

  def self.tied(shown, value)
    return nil if shown.empty?

    { labels: shown.select { |s| s[:score] == value }.map { |s| s[:label] }, score: value }
  end

  def self.tie_text(t)
    t[:labels].size > 1 ? "tie (#{t[:labels].join(', ')}), #{format('%.1f', t[:score])} each" : "#{t[:labels].first} (#{format('%.1f', t[:score])})"
  end

  def self.render(r)
    o = r[:overall]
    out = +"responses: #{o[:responses]}\n\n"
    out << format("%-11s %6s %7s\n", 'overall', 'count', 'share')
    out << format("%-11s %6d %6.1f%%\n", 'promoters', o[:promoters], o[:promoter_share])
    out << format("%-11s %6d %6.1f%%\n", 'passives', o[:passives], o[:passive_share])
    out << format("%-11s %6d %6.1f%%\n", 'detractors', o[:detractors], o[:detractor_share])
    out << format("score: %.1f\n\n", o[:score])
    if r[:segments].empty?
      out << "no segment has #{r[:min_responses]} or more responses (#{r[:hidden]} hidden)\n"
      return out
    end
    w = [r[:segments].map { |s| s[:label].length }.max, 7].max
    out << format("%-#{w}s %9s %9s %8s %10s %7s\n", 'segment', 'responses', 'promoters', 'passives', 'detractors', 'score')
    r[:segments].each do |s|
      out << format("%-#{w}s %9d %9d %8d %10d %7.1f\n", s[:label], s[:responses], s[:promoters], s[:passives], s[:detractors], s[:score])
    end
    out << "\nsegments hidden (fewer than #{r[:min_responses]} responses): #{r[:hidden]}\n"
    out << "best segment: #{tie_text(r[:best])}\n"
    out << "worst segment: #{tie_text(r[:worst])}\n"
    out
  end

  # Returns [path, min_responses]; raises ArgumentError on bad input.
  def self.parse_args(argv)
    args = argv.dup
    path = nil
    min = 1
    until args.empty?
      arg = args.shift
      case arg
      when '--min-responses'
        raise ArgumentError, '--min-responses needs a whole number of 1 or more' if args.empty?

        raw = args.shift.to_s.strip
        raise ArgumentError, "bad --min-responses #{raw.inspect}, expected a whole number of 1 or more" unless raw.match?(/\A\d+\z/) && raw.to_i >= 1

        min = raw.to_i
      when /\A-/ then raise ArgumentError, "unknown option #{arg}"
      else
        raise ArgumentError, "unexpected extra argument #{arg.inspect}" if path

        path = arg
      end
    end
    raise ArgumentError, 'no CSV file given' unless path

    [path, min]
  end
end
