# frozen_string_literal: true

# HTTP core for the Veristack API (https://veristack.id).
#
# Every request sends the X-API-Key header. Keep the key on the server: never ship it in
# browser or mobile code. Uses only the Ruby standard library.

require "base64"
require "cgi"
require "json"
require "pathname"
require "net/http"
require "stringio"
require "uri"

module Veristack
  DEFAULT_BASE_URL = "https://veristack.id/api/v1"

  # Raised for any non-2xx response.
  #
  # Face and document endpoints answer {"error" => {"code", "message"}, "request_id"};
  # synthetic document endpoints answer {"error" => "code", "message"}. Both are read here.
  class Error < StandardError
    # status:     the HTTP status
    # code:       e.g. "insufficient_funds", "rate_limited", "no_face"
    # request_id: quote it when you report a problem, when the API sent one
    # body:       the parsed JSON error body, when there is one
    attr_reader :status, :code, :request_id, :body, :path

    def initialize(status, body, path)
      @status = status
      @body = body
      @path = path
      message = nil
      if body.is_a?(Hash)
        err = body["error"]
        if err.is_a?(Hash)
          @code = err["code"]
          message = err["message"]
        elsif err.is_a?(String)
          @code = err
        end
        message ||= body["message"]
        @request_id = body["request_id"]
      elsif body && !body.to_s.empty?
        message = body.to_s
      end
      super("#{path} -> #{status}: #{message || "HTTP #{status}"}")
    end
  end

  # An image from memory: bytes and a file name (the extension sets the content type).
  Image = Struct.new(:data, :name)

  CONTENT_TYPES = { ".png" => "image/png", ".webp" => "image/webp", ".bmp" => "image/bmp" }.freeze

  class Client
    attr_reader :api_key, :base_url

    def initialize(api_key, base_url: DEFAULT_BASE_URL, timeout: 60)
      raise ArgumentError, "Veristack: an API key is required (set VERISTACK_API_KEY)." if api_key.nil? || api_key.empty?

      @api_key = api_key
      @base_url = (base_url || DEFAULT_BASE_URL).sub(%r{/+\z}, "")
      @timeout = timeout
    end

    # Sends a request and returns the parsed JSON (or the text). Raises Veristack::Error on non-2xx.
    def request(method, path, json: nil, form: nil, query: nil)
      uri = URI("#{@base_url}#{path}")
      query = (query || {}).reject { |_, v| v.nil? || v == "" }
      uri.query = URI.encode_www_form(query) unless query.empty?

      req = Net::HTTP.const_get(method.to_s.capitalize).new(uri)
      req["X-API-Key"] = @api_key
      req["Accept"] = "application/json"
      if form
        req.set_form(form, "multipart/form-data")
      elsif json
        req["Content-Type"] = "application/json"
        req.body = JSON.generate(json)
      end

      res = http_for(uri).request(req)
      data = parse(res.body)
      raise Error.new(res.code.to_i, data, path) unless res.is_a?(Net::HTTPSuccess)

      data
    end

    # POST multipart/form-data. +files+ is a list of [field, image] pairs and +fields+ a hash of
    # plain form values; nil images and values are skipped. An image is a file path, an open
    # IO, or a Veristack::Image.
    def multipart(path, files, fields = {})
      form = files.reject { |_, image| image.nil? }.map { |name, image| file_part(name.to_s, image) }
      fields.each do |key, value|
        next if value.nil?

        form << [key.to_s, value == true ? "true" : value == false ? "false" : value.to_s]
      end
      request(:post, path, form: form)
    end

    # Downloads a URL returned by the API (preview_url, download_url, ...). The key is sent
    # only to the API's own host, never to a third-party URL.
    def download(url)
      uri = URI(url)
      req = Net::HTTP::Get.new(uri)
      req["X-API-Key"] = @api_key if uri.host == URI(@base_url).host
      res = http_for(uri).request(req)
      raise Error.new(res.code.to_i, res.body, url) unless res.is_a?(Net::HTTPSuccess)

      res.body
    end

    private

    # URL-encodes one path segment.
    def seg(value)
      CGI.escape(value.to_s).gsub("+", "%20")
    end

    def http_for(uri)
      http = Net::HTTP.new(uri.host, uri.port)
      http.use_ssl = uri.scheme == "https"
      http.open_timeout = @timeout
      http.read_timeout = @timeout
      # Net::HTTP#request starts the connection when it is not started.
      http
    end

    def parse(body)
      return nil if body.nil? || body.empty?

      JSON.parse(body)
    rescue JSON::ParserError
      body
    end

    def file_part(name, image)
      case image
      when Image
        io, filename = StringIO.new(image.data), image.name
      when String, Pathname
        io, filename = StringIO.new(File.binread(image.to_s)), File.basename(image.to_s)
      else
        raise ArgumentError, "An image must be a path, an IO or a Veristack::Image." unless image.respond_to?(:read)

        io = StringIO.new(image.read)
        filename = File.basename(image.respond_to?(:path) ? image.path.to_s : "image.jpg")
      end
      [name, io, { filename: filename, content_type: CONTENT_TYPES.fetch(File.extname(filename).downcase, "image/jpeg") }]
    end
  end

  # Reads a file into a base64 string, e.g. for the *_base64 methods.
  def self.file_to_base64(path)
    Base64.strict_encode64(File.binread(path))
  end

  # Tiny .env loader (KEY=value lines; variables already set win).
  def self.load_dotenv(path)
    return unless File.exist?(path)

    File.readlines(path, chomp: true).each do |line|
      line = line.strip
      next if line.empty? || line.start_with?("#") || !line.include?("=")

      key, value = line.split("=", 2)
      ENV[key.strip] ||= value.strip.delete_prefix('"').delete_suffix('"').delete_prefix("'").delete_suffix("'")
    end
  end

  # JSON form of a base64 image: {"image_base64" => "..."}.
  def self.image_json(base64)
    { "image_base64" => base64 }
  end
end
