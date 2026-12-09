# frozen_string_literal: true

# Full identity verification in one call: read the ID, check the selfie is a live person and match
# it to the photo on the ID. Add --document-liveness to also check the ID is genuine.
# Usage: ruby examples/verify.rb [id_front.jpg] [selfie.jpg] [id_back.jpg] [--document-liveness]
# With no arguments it uses a sample document and a sample selfie of someone else, so the face
# match fails: use your own ID and selfie to see a pass.
require_relative "_common"

opts = {}
OptionParser.new do |o|
  o.on("--document-liveness") { opts[:document_liveness] = true }
  o.on("--json") { opts[:json] = true }
end.parse!

MARK = { true => "PASS", false => "FAIL", nil => "  - " }.freeze

run do
  vs = client
  front = image_arg(ARGV[0], "doc-passport-card-front.jpg")
  selfie = image_arg(ARGV[1], "selfie-sample.jpg")
  back = ARGV[0] ? (ARGV[2] && image_arg(ARGV[2])) : image_arg(nil, "doc-passport-card-back.jpg")
  res = vs.verify_identity(front, selfie, back, check_document_liveness: opts[:document_liveness])
  show "POST /verify", res if opts[:json]

  s = Veristack.summarize(res["document"])
  puts "\nDocument   #{s[:document] || "not recognised"}"
  puts "Holder     #{s[:name]}" if s[:name]
  puts "\nChecks"
  (res["checks"] || []).each do |c|
    puts format("  %s  %-18s %s", MARK.fetch(c["passed"], "  - "), c["name"], c["detail"])
  end
  # pass: every check passed; fail: a check failed; review: a check could not run.
  puts "\nDecision: #{res["decision"].to_s.upcase}"
end
