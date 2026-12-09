# frozen_string_literal: true

# Shared setup for the examples: puts lib/ on the load path, loads .env, builds a client,
# resolves sample images and prints results.
ROOT = File.expand_path("..", __dir__)
$LOAD_PATH.unshift(File.join(ROOT, "lib"))

require "fileutils"
require "json"
require "optparse"
require "veristack"

$stdout.set_encoding(Encoding::UTF_8) # Windows consoles may not default to UTF-8
Veristack.load_dotenv(File.join(ROOT, ".env"))
SAMPLES_DIR = File.join(ROOT, ENV.fetch("VERISTACK_SAMPLES_DIR", "samples"))
OUT = File.join(ROOT, "out")

def client
  key = ENV["VERISTACK_API_KEY"]
  abort "Missing VERISTACK_API_KEY. Copy .env.example to .env and add your key." if key.nil? || key.empty?

  base = ENV["VERISTACK_BASE_URL"]
  Veristack::Client.new(key, base_url: base.nil? || base.empty? ? Veristack::DEFAULT_BASE_URL : base)
end

# Resolves an image argument (a path, or a file name in samples/), falling back to a sample.
def image_arg(arg, fallback = nil)
  path = arg || fallback
  return nil unless path

  path = File.join(SAMPLES_DIR, path) unless File.exist?(path)
  abort "Image not found: #{arg || fallback}" unless File.exist?(path)
  File.expand_path(path)
end

def shorten(value)
  case value
  when String then value.length > 120 ? "#{value[0, 40]}... (#{value.length} chars)" : value
  when Hash then value.transform_values { |v| shorten(v) }
  when Array then value.map { |v| shorten(v) }
  else value
  end
end

# Prints JSON with long strings (base64) shortened.
def show(label, data)
  puts "\n=== #{label} ==="
  puts JSON.pretty_generate(shorten(data))
end

# Runs an example, printing API errors clearly.
def run
  yield
rescue Veristack::Error => e
  warn "\nAPI error #{e.status}#{e.code ? " (#{e.code})" : ""}: #{e.message}"
  warn JSON.pretty_generate(e.body) if e.body.is_a?(Hash)
  warn "Request id: #{e.request_id} (quote it if you contact support)" if e.request_id
  exit 1
end
