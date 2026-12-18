#!/usr/bin/env ruby
require "yaml"

def words(list) = /(?<![\w-])(?:#{list.map { Regexp.escape(_1) }.join("|")})(?![\w-])/i
def shaded(list) = /(?<![\w'’-])(?:(?!(?:#{FILLER.join("|")})[\s-])\w+[\s-]+)+(?:#{list.join("|")})(?![\w-])/i

FILLER = %w[a an the is are be was it its this that and or also of to in on for with as by use using
            like love want need prefer pick choose make set go do try keep change switch just plain
            pure please theme colour color]

SETTINGS = {
  "theme_colour" => {
    names: words(["theme colour", "colour", "color", "theme"]),
    values: words(%w[green red blue orange purple yellow black white]),
    shades: shaded(%w[green red blue orange purple yellow black white]),
    say: "The theme colour will be %s."
  },
  "template_engine" => {
    names: words(["template engine", "engine", "templating", "templates", "template"]),
    values: words(%w[erb serbea liquid]),
    say: "The template engine will be %s."
  },
  "title" => {
    names: words(%w[title called named name]),
    say: "The title will be “%s”."
  }
}

QUOTED = /"([^"]*)"|“([^”]*)”/
SENTENCE = /(?:"[^"]*"|“[^”]*”|[^.!?]|[.!?](?=\S))+[.!?]*/
NEGATION = /(?<![\w'])(?:not|no|none|nor|neither|never|cannot|without|except|avoid|instead\s+of|(?:rather|other)\s+than|\w+n['’]t)(?![\w'])/i

def parse(sentence)
  at = {}
  plain = sentence.gsub(QUOTED) do
    m = Regexp.last_match
    at[(m[1] || m[2]).strip] ||= m.begin(0)
    " " * m[0].length
  end
  quotes = at.keys.reject(&:empty?)
  named = SETTINGS.keys.select { plain.match?(SETTINGS[_1][:names]) }

  found = {}
  shades = {}
  SETTINGS.each do |key, s|
    next unless s[:values]
    patterns = [s[:values], s[:shades]].compact
    phrases = patterns.flat_map { plain.scan(_1) }
    if phrases.empty? && named.include?(key)
      phrases = quotes.select { |q| patterns.any? { q.match?(/\A#{_1}\z/) } }
      quotes -= phrases
    end
    next if phrases.empty?
    found[key] = phrases.map { _1.split(/[\s-]+/).last.downcase }.uniq
    shade = phrases.find { _1.match?(/[\s-]/) }
    shades[key] = shade if shade
  end
  spots = named.reject { SETTINGS[_1][:values] }.flat_map do |key|
    plain.to_enum(:scan, SETTINGS[key][:names]).map { [Regexp.last_match.begin(0), key] }
  end.sort
  if spots.any?
    quotes.each do |q|
      key = (spots.reverse.find { _1.first < at[q] } || spots.first).last
      (found[key] ||= []) << q
    end
    quotes = []
  end
  missing = named - found.keys
  conflicts = found.select { |_, v| v.size > 1 }.map { |k, v| "#{k} (#{v.join(' or ')})" }

  return [nil, "no setting or value recognised"] if found.empty? && named.empty? && quotes.empty?
  return [nil, "contains a negation, please rephrase positively"] if plain.match?(NEGATION)
  return [nil, "no known value for #{missing.join(', ')}"] if missing.any?
  return [nil, "quoted text with no setting: #{quotes.map { "\"#{_1}\"" }.join(', ')}"] if quotes.any?
  return [nil, "more than one value for #{conflicts.join(', ')}"] if conflicts.any?
  [found.transform_values(&:first), nil, shades]
end

if $PROGRAM_NAME == __FILE__
  path = ARGV[0] or abort "Usage: ruby settings.rb site.md"

  chunks = [+""]
  File.foreach(path, chomp: true, encoding: "UTF-8") do |line|
    if (item = line[/\A\s*(?:[-*+]|\d+[.)])\s+(.*)/, 1]) then chunks << item
    elsif line.strip.empty? || line.start_with?("#") then chunks << +""
    else chunks.last << " " << line.strip
    end
  end

  config = {}
  notes = {}
  errors = 0
  chunks.flat_map { _1.scan(SENTENCE) }.map(&:strip).reject(&:empty?).each do |sentence|
    result, problem, shades = parse(sentence)
    if problem
      errors += 1
      puts "?? #{sentence}\n   #{problem}"
      next
    end
    puts "ok #{sentence}"
    result.each do |key, value|
      puts "   #{key}: #{value}#{'   !! overrides earlier value' if config.fetch(key, value) != value}"
      config[key] = value
      notes[key] = shades[key]
    end
  end

  abort "\n#{errors} sentence(s) not understood. Nothing saved." if errors > 0
  abort "\nNo settings found." if config.empty?
  puts "\nHere is what I understood:"
  config.each do |key, value|
    puts "  #{format(SETTINGS[key][:say], value)}"
    puts "    !! you wrote \"#{notes[key]}\", read as plain #{value}" if notes[key]
  end
  print "Is this correct? [y/N] "
  abort "Cancelled." unless $stdin.gets.to_s.strip.match?(/\Ay(es)?\z/i)
  File.write("config.yml", config.to_yaml)
  puts "Saved config.yml"
end
