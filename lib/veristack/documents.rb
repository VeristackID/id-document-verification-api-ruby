# frozen_string_literal: true

require "date"
require_relative "core"
require_relative "document_liveness"

module Veristack
  # ID documents and identity verification:
  #
  #   POST /documents/read      recognise an ID and read its printed, MRZ and barcode fields
  #   POST /verify              one call: read the ID, check the selfie is live, match it to the ID
  #
  # (POST /documents/liveness is in document_liveness.rb.) Identifying values are masked
  # ("pii_redacted" => true).
  class Client
    # Reads an ID document: the front, and the back for two-sided cards.
    # Returns { "status" => "ok" | "not_recognized", "document_name", "issuing_state_code",
    #           "full_name", "document_number", "date_of_birth", "date_of_expiry", "is_expired",
    #           "pii_redacted", "fields" => { ...every text field, "MRZ.*", "Barcode.*" }, "warnings" }.
    # Use Veristack.summarize for the main values with fallbacks to "fields".
    def read_document(front, back = nil)
      multipart("/documents/read", [["front", front], ["back", back]])
    end

    # Same as read_document, with base64 strings (plain or data URLs) sent as JSON.
    def read_document_base64(front_base64, back_base64 = nil)
      body = { "front" => Veristack.image_json(front_base64) }
      body["back"] = Veristack.image_json(back_base64) if back_base64
      request(:post, "/documents/read", json: body)
    end

    # Full identity verification in one call: reads the document, checks the selfie is a live
    # person and matches it to the document portrait. With check_document_liveness, also checks
    # the document is genuine. Priced as the sum of the checks it runs.
    # Returns { "decision" => "pass" | "review" | "fail", "checks" => [{ "name", "passed", "detail" }],
    #           "document", "document_liveness", "selfie_liveness", "face_match" }.
    def verify_identity(document_front, selfie, document_back = nil, check_document_liveness: false)
      multipart("/verify", [["document_front", document_front], ["selfie", selfie], ["document_back", document_back]],
                { "check_document_liveness" => check_document_liveness ? true : nil })
    end
  end

  # Groups the engine's "fields" by where they were read. Names without a prefix come from the
  # printed (visual) zone; "MRZ." and "Barcode." prefixes name those zones.
  # Returns { "printed" => {...}, "MRZ" => {...}, "Barcode" => {...} } with the prefix removed.
  def self.split_fields(fields)
    groups = { "printed" => {} }
    (fields || {}).each do |name, value|
      group, sep, key = name.to_s.partition(".")
      group, key = "printed", name.to_s if sep.empty? || group.empty?
      (groups[group] ||= {})[key] = value
    end
    groups
  end

  # True when an ISO date (YYYY-MM-DD) is in the past. Masked or other formats give false.
  def self.past?(value)
    m = /\A(\d{4})-(\d{2})-(\d{2})\z/.match(value.to_s)
    return false unless m

    Date.new(m[1].to_i, m[2].to_i, m[3].to_i) < Date.today
  rescue Date::Error
    false
  end

  # The main values of a /documents/read result. The top-level values can be nil, so each one
  # falls back to the engine's own field names in "fields". Identifying values may be masked.
  def self.summarize(doc)
    doc ||= {}
    f = doc["fields"] || {}
    pick = ->(*values) { values.find { |v| !v.nil? && v != "" } }
    given = pick.call(doc["given_names"], f["givenNames"], f["MRZ.givenNames"])
    surname = pick.call(doc["surname"], f["surname"], f["MRZ.surname"])
    expiry = pick.call(doc["date_of_expiry"], f["dateOfExpiry"], f["MRZ.dateOfExpiry"])
    expired = doc["is_expired"]
    expired = true if expired.nil? && past?(expiry)
    {
      recognised: doc["status"] == "ok",
      document: doc["document_name"],
      country: pick.call(doc["issuing_state_code"], f["issuingStateCode"], f["MRZ.issuingStateCode"]),
      name: pick.call(doc["full_name"], f["surnameAndGivenNames"], [given, surname].compact.join(" ")),
      number: pick.call(doc["document_number"], f["documentNumber"], f["MRZ.documentNumber"]),
      birth: pick.call(doc["date_of_birth"], f["dateOfBirth"], f["MRZ.dateOfBirth"]),
      expiry: expiry,
      expired: expired,
      specimen: doc["is_specimen"],
      sex: pick.call(doc["sex"], f["sex"], f["MRZ.sex"]),
      nationality: pick.call(doc["nationality"], f["nationality"], f["MRZ.nationality"]),
      masked: doc["pii_redacted"] == true
    }
  end
end
