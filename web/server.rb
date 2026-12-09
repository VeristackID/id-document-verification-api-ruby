# frozen_string_literal: true

# Browser demo server: serves web/public and proxies /api/* to Veristack, adding the
# X-API-Key header here so the key never reaches the browser.
#
# Usage: bundle exec ruby web/server.rb
require "net/http"
require "webrick"

ROOT = File.expand_path("..", __dir__)
$LOAD_PATH.unshift(File.join(ROOT, "lib"))
require "veristack"

Veristack.load_dotenv(File.join(ROOT, ".env"))
API_KEY = ENV["VERISTACK_API_KEY"]
abort "Missing VERISTACK_API_KEY. Copy .env.example to .env and add your key." if API_KEY.nil? || API_KEY.empty?

BASE_URL = (ENV["VERISTACK_BASE_URL"].to_s.empty? ? Veristack::DEFAULT_BASE_URL : ENV["VERISTACK_BASE_URL"]).sub(%r{/+\z}, "")
PORT = Integer(ENV.fetch("PORT", "3063"))

# Veristack paths the proxy forwards. Anything else gets a 404.
ALLOWED = [
  %r{\A/documents/(read|liveness)\z},
  %r{\A/verify\z}
].freeze

def json_error(res, status, body)
  res.status = status
  res["Content-Type"] = "application/json"
  res.body = body
end

server = WEBrick::HTTPServer.new(
  Port: PORT, BindAddress: "127.0.0.1", AccessLog: [],
  Logger: WEBrick::Log.new($stderr, WEBrick::Log::WARN)
)

# Forwards /api/* to Veristack. It handles every HTTP method (GET, POST, DELETE, ...).
class Proxy < WEBrick::HTTPServlet::AbstractServlet
  def service(req, res)
    path = req.path.delete_prefix("/api")
    unless ALLOWED.any? { |re| re.match?(path) }
      return json_error(res, 404, '{"error":"not_proxied","message":"This path is not exposed by the demo."}')
    end

    uri = URI("#{BASE_URL}#{path}")
    uri.query = req.query_string if req.query_string && !req.query_string.empty?
    up_req = Net::HTTP.const_get(req.request_method.capitalize).new(uri)
    up_req["X-API-Key"] = API_KEY
    up_req["Content-Type"] = req["Content-Type"] if req["Content-Type"]
    up_req.body = req.body if req.body

    started = Time.now
    begin
      up = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https", read_timeout: 120) { |http| http.request(up_req) }
    rescue StandardError => e
      return json_error(res, 502, JSON.generate("error" => "proxy_error", "message" => e.message))
    end
    puts "#{req.request_method} #{path} -> #{up.code} (#{((Time.now - started) * 1000).round} ms)"
    res.status = up.code.to_i
    res["Content-Type"] = up["Content-Type"] || "application/json"
    res["Cache-Control"] = "no-store"
    res.body = up.body.to_s
  end
end

server.mount("/api", Proxy)

server.mount("/samples", WEBrick::HTTPServlet::FileHandler, File.join(ROOT, "samples")) if Dir.exist?(File.join(ROOT, "samples"))
server.mount("/lib", WEBrick::HTTPServlet::FileHandler, File.join(ROOT, "web", "lib")) if Dir.exist?(File.join(ROOT, "web", "lib"))
server.mount("/", WEBrick::HTTPServlet::FileHandler, File.join(ROOT, "web", "public"))

trap("INT") { server.shutdown }
puts "Veristack document demo (Ruby) on http://localhost:#{PORT}  (API: #{BASE_URL})"
server.start
