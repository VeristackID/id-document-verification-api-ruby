# frozen_string_literal: true

# Document liveness: is the document in the photo a genuine original, or a printed copy, a
# screen replay or a document with a swapped portrait? One image per call.
# Usage: ruby examples/liveness.rb [document.jpg ...] [--threshold 0.5] [--json]
#        (default: the doc-passport.jpg sample)
require_relative "_common"

opts = {}
OptionParser.new do |o|
  o.on("--threshold N", Float) { |v| opts[:threshold] = v }
  o.on("--json") { opts[:json] = true }
end.parse!

run do
  vs = client
  files = ARGV.empty? ? [image_arg(nil, "doc-passport.jpg")] : ARGV.map { |p| image_arg(p) }
  files.each do |file|
    res = vs.document_liveness(file, threshold: opts[:threshold])
    show "POST /documents/liveness", res if opts[:json]
    verdict = res["decision"] == "genuine" ? "GENUINE" : "SUSPECTED ATTACK"
    puts "\n#{File.basename(file)}: #{verdict} (threshold #{(res["policy"] || {})["threshold"]})"
    Veristack.liveness_scores(res).each do |s|
      score = s[:score].nil? ? "not checked" : format("%.2f", s[:score])
      mark = s[:flagged] ? "FLAG" : s[:score].nil? ? "   -" : "  ok"
      puts format("  %s  %-22s %s", mark, s[:label], score)
    end
    (res["warnings"] || []).each { |w| puts "  ! #{w}" }
  end
end
