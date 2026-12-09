# frozen_string_literal: true

# Batch: read every image in a folder and write the main fields to out/documents.csv.
# One /documents/read call per image (each image is treated as a front side).
# Usage: ruby examples/batch.rb [folder] [--concurrency 3]
require "csv"
require_relative "_common"

concurrency = 3
OptionParser.new { |o| o.on("--concurrency N", Integer) { |v| concurrency = v } }.parse!

COLUMNS = %w[file status document country name number birth expiry expired masked warnings error].freeze
EXTENSIONS = %w[.jpg .jpeg .png .webp .bmp].freeze

run do
  vs = client
  folder = ARGV[0] || SAMPLES_DIR
  files = Dir.children(folder).sort.select { |f| EXTENSIONS.include?(File.extname(f).downcase) && !f.start_with?("selfie") }
  abort "No images in #{folder}" if files.empty?

  queue = Queue.new
  files.each_with_index { |f, i| queue << [f, i] }
  rows = Array.new(files.length)
  workers = Array.new([concurrency, 1].max) do
    Thread.new do
      loop do
        name, i = queue.pop(true)
        begin
          doc = vs.read_document(File.join(folder, name))
          s = Veristack.summarize(doc)
          puts "OK   #{name}: #{s[:document] || "not recognised"}"
          rows[i] = { "file" => name, "status" => doc["status"], "document" => s[:document], "country" => s[:country],
                      "name" => s[:name], "number" => s[:number], "birth" => s[:birth], "expiry" => s[:expiry],
                      "expired" => s[:expired], "masked" => s[:masked], "warnings" => (doc["warnings"] || []).join("; "),
                      "error" => "" }
        rescue Veristack::Error => e
          puts "FAIL #{name}: #{e.message}"
          rows[i] = { "file" => name, "status" => "error", "error" => e.message }
        end
      rescue ThreadError
        break
      end
    end
  end
  workers.each(&:join)

  FileUtils.mkdir_p(OUT)
  out = File.join(OUT, "documents.csv")
  CSV.open(out, "w") do |csv|
    csv << COLUMNS
    rows.each { |r| csv << COLUMNS.map { |c| r[c] } }
  end
  puts "\n#{rows.length} row(s) -> out/documents.csv"
end
