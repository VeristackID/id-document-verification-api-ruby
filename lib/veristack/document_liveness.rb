# frozen_string_literal: true

require_relative "core"

module Veristack
  # Document liveness: POST /documents/liveness. Is the document in one photo a genuine
  # original, or a printed copy, a screen replay or a document with a swapped portrait?
  class Client
    # Returns { "decision" => "genuine" | "suspected_attack", "flagged" => [...], "policy",
    #           "scores" => { "portrait_replacement", "printed_copy", "screen_replay" }, "warnings" }.
    # Higher scores mean that attack is less likely; a nil score was not checked.
    def document_liveness(image, threshold: nil)
      multipart("/documents/liveness", [["image", image]], { "threshold" => threshold })
    end

    # Same as document_liveness, with a base64 string (plain or data URL) sent as JSON.
    def document_liveness_base64(base64, threshold: nil)
      body = { "image" => Veristack.image_json(base64) }
      body["threshold"] = threshold unless threshold.nil?
      request(:post, "/documents/liveness", json: body)
    end
  end

  # "dateOfExpiry" -> "Date of expiry", "portrait_replacement" -> "Portrait replacement".
  def self.humanize(key)
    s = key.to_s.gsub(/[_.]+/, " ").gsub(/([a-z0-9])([A-Z])/, '\1 \2').strip.downcase
    s.empty? ? s : s[0].upcase + s[1..]
  end

  # The scores of a document liveness result, worst first:
  # [{ key:, label:, score:, flagged: }]. A nil score was not checked.
  def self.liveness_scores(result)
    flagged = Array((result || {})["flagged"])
    rows = ((result || {})["scores"] || {}).map do |key, score|
      { key: key, label: humanize(key), score: score, flagged: flagged.include?(key) }
    end
    rows.sort_by { |r| [r[:score].nil? ? 2 : r[:score], r[:key]] }
  end

  # Turns a document liveness result into an outcome for your own flow: [outcome, reason].
  #
  #   :accept  a genuine document
  #   :reject  suspected attack: the reason names the flagged attack(s)
  def self.gate(result)
    return [:accept, "The document looks like a genuine original."] if result["decision"] == "genuine"

    flagged = Array(result["flagged"]).map { |k| k.to_s.tr("_", " ") }
    [:reject, flagged.empty? ? "Suspected attack." : "Suspected attack: #{flagged.join(", ")}."]
  end
end
