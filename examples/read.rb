# frozen_string_literal: true

# Read an ID: document type, holder fields, and every field from the printed zone, MRZ and barcode.
# Usage: ruby examples/read.rb [front.jpg] [back.jpg] [--json]
require_relative "_common"

json = false
OptionParser.new { |o| o.on("--json") { json = true } }.parse!

def section(title, rows)
  return if rows.empty?

  puts "\n#{title}"
  width = [28, rows.map { |k, _| k.length }.max].min
  rows.each { |k, v| puts "  #{k.ljust(width)}  #{v}" }
end

run do
  vs = client
  front = image_arg(ARGV[0], "doc-nv-license-front.jpg")
  back = ARGV[0] ? (ARGV[1] && image_arg(ARGV[1])) : image_arg(nil, "doc-nv-license-back.jpg")
  doc = vs.read_document(front, back)
  show "POST /documents/read", doc if json

  s = Veristack.summarize(doc)
  unless s[:recognised]
    puts "\nDocument not recognised. Try a sharper, straight-on photo with the whole document in frame."
    next
  end
  puts "\n#{s[:document]}#{s[:country] ? " (#{s[:country]})" : ""}#{s[:specimen] ? "  [specimen]" : ""}"
  expiry = s[:expiry] && "#{s[:expiry]}#{s[:expired] ? "  (EXPIRED)" : ""}"
  holder = [["Name", s[:name]], ["Document number", s[:number]], ["Date of birth", s[:birth]],
            ["Date of expiry", expiry], ["Sex", s[:sex]], ["Nationality", s[:nationality]]]
  section "Holder & document", holder.reject { |_, v| v.nil? || v.to_s.empty? }

  Veristack.split_fields(doc["fields"]).each do |group, fields|
    rows = fields.map { |k, v| [Veristack.humanize(k), v.to_s.tr("\n", ",")] }
    section group == "printed" ? "Printed fields" : group, rows
  end
  puts "\nIdentifying values are masked (pii_redacted: true)." if s[:masked]
  (doc["warnings"] || []).each { |w| puts "! #{w}" }
end
