# ID document verification API client for Ruby: OCR, MRZ and barcode reading, document liveness and ID + selfie check

![Ruby 3.0+](https://img.shields.io/badge/ruby-%3E%3D3.0-CC342D?logo=ruby&logoColor=white)
[![License: MIT](https://img.shields.io/badge/license-MIT-green.svg)](LICENSE)
[![API docs](https://img.shields.io/badge/docs-veristack.id-155737)](https://veristack.id/docs?utm_source=github&utm_medium=readme&utm_campaign=id-document-verification-api-ruby&utm_content=badge#document)

[![Sign in with GitHub to get a free API key](https://img.shields.io/badge/Free%20API%20key-Sign%20in%20with%20GitHub%20%E2%86%92-155737?style=for-the-badge&logo=github&logoColor=white)](https://veristack.id/api/v1/auth/github?source=gh-id-rb&next=/account)

**New to Veristack?** [Sign in with GitHub](https://veristack.id/api/v1/auth/github?source=gh-id-rb&next=/account) and your API key and free starting balance are ready in your account.

Ruby 3.0+ client and runnable scripts for the [Veristack ID document recognition API](https://veristack.id/apis/id-document-recognition?utm_source=github&utm_medium=readme&utm_campaign=id-document-verification-api-ruby&utm_content=intro), built on the standard library (`net/http`, no gems for the client). A local browser demo is included. `read_document` recognises passports, ID cards and driver's licenses and returns the printed fields, MRZ and barcode data. `document_liveness` checks that a document is a genuine original (not a printed copy, screen replay or swapped portrait). `verify_identity` does it all in one call: read the ID, check the selfie is live and match it to the portrait. Includes a batch example that writes a CSV.

Looking for another language? See [id-document-verification-api-javascript](https://github.com/veristack-ai/id-document-verification-api-javascript), [id-document-verification-api-python](https://github.com/veristack-ai/id-document-verification-api-python) and [id-document-verification-api-go](https://github.com/veristack-ai/id-document-verification-api-go).

**[API reference](https://veristack.id/docs?utm_source=github&utm_medium=readme&utm_campaign=id-document-verification-api-ruby&utm_content=quicklinks#document)** |
**[Try it in the browser](https://veristack.id/playground?utm_source=github&utm_medium=readme&utm_campaign=id-document-verification-api-ruby&utm_content=quicklinks)** |
**[Product page](https://veristack.id/apis/id-document-recognition?utm_source=github&utm_medium=readme&utm_campaign=id-document-verification-api-ruby&utm_content=quicklinks)**

| Endpoint | What it does | Client method |
|---|---|---|
| `POST /documents/read` | Recognises an ID and reads its printed zone, MRZ and barcodes | `read_document`, `read_document_base64` |
| `POST /documents/liveness` | Checks that an ID photo shows a genuine original | `document_liveness`, `document_liveness_base64` |
| `POST /verify` | One call: read the ID, check the selfie is live, match it to the ID portrait | `verify_identity` |

## Setup

Ruby 3.0+. The client needs no gems. Get your API key from your [Veristack account](https://veristack.id/api/v1/auth/github?source=gh-id-rb&next=/account) (sign in with GitHub), then set it in `.env`.

```bash
cp .env.example .env     # set VERISTACK_API_KEY
bundle install           # only for the browser demo (WEBrick)
```

## Command-line examples

With no arguments, each example uses the images in `samples/`.

```bash
ruby examples/read.rb                                     # a sample driver's license
ruby examples/read.rb front.jpg back.jpg --json           # your own ID

ruby examples/liveness.rb                                 # the doc-passport.jpg sample
ruby examples/liveness.rb id.jpg --threshold 0.5          # your own photo

ruby examples/verify.rb --document-liveness               # ID + selfie in one call (samples)
ruby examples/verify.rb id_front.jpg selfie.jpg id_back.jpg  # your own ID and selfie

ruby examples/batch.rb                                    # every image in samples/ -> out/documents.csv
ruby examples/batch.rb ./scans --concurrency 5            # your own folder
```

## Browser demo

The demo runs with your own key. If you do not have one yet, you can [get a free API key by signing in with GitHub](https://veristack.id/api/v1/auth/github?source=gh-id-rb&next=/account).

```bash
bundle exec ruby web/server.rb   # http://localhost:3063
```

- **Read:** shows the document type and holder fields, plus the printed, MRZ and barcode fields.
- **Document liveness:** one score per attack, with flagged attacks highlighted.
- **Verify identity:** runs `POST /verify` and lists every check with its result.

The browser only talks to `web/server.rb`, which adds `X-API-Key` and forwards only `/documents/read`, `/documents/liveness` and `/verify`. The key never reaches the browser.

## Using the client

```ruby
require "veristack"

vs = Veristack::Client.new(ENV.fetch("VERISTACK_API_KEY"))

doc = vs.read_document("front.jpg", "back.jpg")
s = Veristack.summarize(doc)                    # { document:, name:, number:, expiry:, expired:, masked: ... }
groups = Veristack.split_fields(doc["fields"])  # "printed", "MRZ", "Barcode"

live = vs.document_liveness("front.jpg")
live["decision"]                                # "genuine" or "suspected_attack"

res = vs.verify_identity("front.jpg", "selfie.jpg")
res["decision"]                                 # "pass", "review" or "fail"
res["checks"]                                   # [{ "name" => "face_match", "passed" => true, "detail" => "..." }, ...]
```

Errors are `Veristack::Error` exceptions with `status`, `code`, `message` and `request_id`. Images can be a file path, an open IO or a `Veristack::Image.new(bytes, "selfie.jpg")`.

## Reading the results

- `/documents/read`: `status` is `ok` or `not_recognized`. `fields` holds every text field found, under the engine's own names, which vary by document. Names with an `MRZ.` or `Barcode.` prefix come from those zones. The top-level values (`full_name`, `date_of_expiry`, `is_expired`, ...) can be `null`, so `summarize` falls back to `fields`.
- Identifying values are masked (`pii_redacted: true`, for example `D*******9`). Document name, issuing state, and issue and expiry dates are not masked. Portrait crops are not returned: to match a selfie, send the document photo itself to face compare, or use `/verify`.
- `/documents/liveness`: `decision` is `genuine` or `suspected_attack`. For each score, higher means that attack is less likely. `flagged` lists the scores below the threshold (default 0.5), and a `null` score was not checked.
- `/verify`: `decision` is `fail` if any check failed, `review` if a check could not run, otherwise `pass`. Each check's `passed` is `true`, `false` or `null`. It is priced as the sum of the checks it runs.
- Errors look like `{"error": {"code", "message"}, "request_id"}`. `401` means a bad key, `402` a balance that is too low `413` an image over 10 MB or 40 megapixels, `422` an unreadable image, and `503` an engine that can't serve the request right now. Quote the `request_id` if you contact support. Failed requests are not charged.

The `doc-*.jpg` images are specimen documents with sample data. `selfie-sample.jpg` comes from Wikimedia Commons under CC BY-SA. See `samples/ATTRIBUTION.txt`.

## FAQ

**How do I read an ID or passport in Ruby?**  
Call `vs.read_document(front, back)` and use `Veristack.summarize` for the main values. The MRZ and barcode fields are in `fields` under `MRZ.` and `Barcode.` prefixes.

**Why are some values masked?**  
Identifying values are masked (`pii_redacted: true`) unless your key is allowed to receive them. Document name, issuing state and dates are not masked.

**Can one call do reading, liveness and face match?**  
Yes. `POST /verify` reads the ID, checks the selfie is live and matches it to the portrait. Add the document liveness check with one flag.

## Learn more

- [Product page](https://veristack.id/apis/id-document-recognition?utm_source=github&utm_medium=readme&utm_campaign=id-document-verification-api-ruby&utm_content=learn-more)
- [Guide: Read an ID document and its MRZ](https://veristack.id/guides/read-id-document-mrz?utm_source=github&utm_medium=readme&utm_campaign=id-document-verification-api-ruby&utm_content=learn-more)
- [KYC onboarding use case](https://veristack.id/use-cases/kyc-onboarding?utm_source=github&utm_medium=readme&utm_campaign=id-document-verification-api-ruby&utm_content=learn-more)
- [API reference](https://veristack.id/docs?utm_source=github&utm_medium=readme&utm_campaign=id-document-verification-api-ruby&utm_content=learn-more#document)
- [Pricing](https://veristack.id/pricing?utm_source=github&utm_medium=readme&utm_campaign=id-document-verification-api-ruby&utm_content=learn-more)

## Other Veristack examples

| API | JavaScript | Python | Go | Ruby |
|---|---|---|---|---|
| Face recognition | [JavaScript](https://github.com/veristack-ai/face-recognition-api-javascript) | [Python](https://github.com/veristack-ai/face-recognition-api-python) | [Go](https://github.com/veristack-ai/face-recognition-api-go) | [Ruby](https://github.com/veristack-ai/face-recognition-api-ruby) |
| Face liveness | [JavaScript](https://github.com/veristack-ai/face-liveness-api-javascript) | [Python](https://github.com/veristack-ai/face-liveness-api-python) | [Go](https://github.com/veristack-ai/face-liveness-api-go) | [Ruby](https://github.com/veristack-ai/face-liveness-api-ruby) |
| ID document verification | [JavaScript](https://github.com/veristack-ai/id-document-verification-api-javascript) | [Python](https://github.com/veristack-ai/id-document-verification-api-python) | [Go](https://github.com/veristack-ai/id-document-verification-api-go) | **this repo** |
| Document liveness | [JavaScript](https://github.com/veristack-ai/document-liveness-api-javascript) | [Python](https://github.com/veristack-ai/document-liveness-api-python) | [Go](https://github.com/veristack-ai/document-liveness-api-go) | [Ruby](https://github.com/veristack-ai/document-liveness-api-ruby) |
| Synthetic test documents | [JavaScript](https://github.com/veristack-ai/synthetic-test-documents-api-javascript) | [Python](https://github.com/veristack-ai/synthetic-test-documents-api-python) | [Go](https://github.com/veristack-ai/synthetic-test-documents-api-go) | [Ruby](https://github.com/veristack-ai/synthetic-test-documents-api-ruby) |

## About Veristack

[Veristack](https://veristack.id/?utm_source=github&utm_medium=readme&utm_campaign=id-document-verification-api-ruby&utm_content=about) provides developer APIs for face recognition, face liveness,
ID document verification, document liveness and synthetic test documents, all behind one API key.
Questions or integration help: [veristack.id](https://veristack.id/?utm_source=github&utm_medium=readme&utm_campaign=id-document-verification-api-ruby&utm_content=contact).

Ready to build? [Get your free API key with GitHub](https://veristack.id/api/v1/auth/github?source=gh-id-rb&next=/account).
