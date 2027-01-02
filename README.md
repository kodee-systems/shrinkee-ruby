![Shrinkee](https://shrinkee.com/brand/readme-header-1280x320.png)

# Shrinkee Ruby SDK

[![Gem](https://img.shields.io/gem/v/shrinkee)](https://rubygems.org/gems/shrinkee) [![CI](https://github.com/kodee-systems/shrinkee-ruby/actions/workflows/ci.yml/badge.svg)](https://github.com/kodee-systems/shrinkee-ruby/actions/workflows/ci.yml) [![Ruby 3.3+](https://img.shields.io/badge/Ruby-3.3%2B-CC342D)](https://www.ruby-lang.org) [![License: MIT](https://img.shields.io/badge/license-MIT-blue)](https://github.com/kodee-systems/shrinkee-ruby/blob/main/LICENSE)

Use the [Shrinkee](https://shrinkee.com) API from Ruby to compress, convert, and resize images. Send JPEG, PNG, WebP, AVIF, JPEG XL, HEIC, TIFF, or GIF. Get back an optimized JPEG, PNG, WebP, AVIF, or JPEG XL. Processing runs on Shrinkee's servers, so you don't have to run or scale it yourself.

- **No image libraries to install.** HEIC, AVIF, and JPEG XL work without native codecs on your machine.
- **No gain, no charge.** When the format and the dimensions stay the same and the image can't get smaller, you get the original back and it isn't billed.
- **Safe retries.** Server-busy responses and network errors are retried automatically, and the same job isn't billed twice.
- **Whole folders.** `process_many` processes up to 16 images at a time and yields each result as soon as it's ready.
- **No runtime dependencies.** The gem uses Ruby's own `net/http`.

Ruby 3.3 or newer.

## Quickstart

1. Create a key at [shrinkee.com/dashboard/api](https://shrinkee.com/dashboard/api). 100 images a month free, no card. After that from 5 USD a month, 2.95 USD per 1,000 images ([Pricing](#pricing)).
2. Set the environment variable `SHRINKEE_API_KEY`: `export SHRINKEE_API_KEY="..."` on macOS and Linux, `$env:SHRINKEE_API_KEY = "..."` in PowerShell.
3. Install the package and put a `photo.jpg` in the project folder.

```bash
gem install shrinkee
```

Save this as `quickstart.rb` and run it with `ruby quickstart.rb`:

```ruby
require 'shrinkee'

client = Shrinkee::Client.new(ENV.fetch('SHRINKEE_API_KEY'))

result = client.optimize('photo.jpg', format: 'webp')
File.binwrite('photo.webp', result.data)

puts "photo.jpg #{File.size('photo.jpg')} bytes -> photo.webp #{result.data.bytesize} bytes"
```

It writes `photo.webp` and prints both sizes.

## Common tasks

These snippets use the `client` from the quickstart. Imports are omitted for brevity. Complete programs are in [`examples/`](https://github.com/kodee-systems/shrinkee-ruby/tree/main/examples).

### Convert HEIC photos to JPEG

Convert iPhone photos to JPEG for wider compatibility.

```ruby
result = client.optimize('IMG_0042.heic', format: 'jpeg', quality: 80)
File.binwrite('IMG_0042.jpg', result.data)
```

### Make WebP and AVIF

Create both formats from the same image.

```ruby
%w[webp avif].each do |format|
  result = client.optimize('photo.jpg', format: format)
  File.binwrite("photo.#{format}", result.data)
end
```

### Make a thumbnail

The image fits inside the box and keeps its proportions. Nothing is cropped or enlarged.

```ruby
result = client.resize('photo.jpg', width: 400, height: 400, format: 'webp')
File.binwrite('thumb.webp', result.data)
```

### Make sizes for `srcset`

If you set only the width, the height is calculated to keep the proportions. Each size is billed as one image.

```ruby
[400, 800, 1600].each do |width|
  result = client.resize('photo.jpg', width: width, format: 'webp')
  File.binwrite("photo-#{width}.webp", result.data)
end
```

### Shrink without changing the format

Omit `format` to keep the format of a JPEG, PNG, WebP, AVIF, or JPEG XL. HEIC, TIFF, and GIF become JPEG.

```ruby
result = client.optimize('logo.png')
if result.original_kept
  puts 'Already as small as it gets, not billed'
else
  File.binwrite('logo.png', result.data)
end
```

### Work with bytes instead of files

Use this when the image is already in memory, for example after an upload or a download from object storage.

```ruby
data = File.binread('photo.jpg') # or any IO: File.open, StringIO, ...
result = client.optimize(data, format: 'webp')

result.data # binary String
result.content_type # "image/webp"
```

### Process a whole folder

A failed image doesn't stop the others. Only a 401, 402, or 403, or `DAILY_CAP_REACHED` stops the run.

```ruby
files = Dir['photos/*'].select { |path| File.file?(path) }
FileUtils.mkdir_p('optimized')

client.process_many(files, format: 'webp', quality: 80, concurrency: 8).each do |item|
  if item.ok
    File.binwrite("optimized/#{File.basename(item.id, '.*')}.webp", item.result.data)
  else
    warn "#{item.id}: #{item.error.code} #{item.error.message}"
  end
end
```

Files that differ only in the extension get the same output name here, so add something to the name if your folder has such pairs.

### Optimize uploads

A handler for Rails. It returns 413 or 422 when the API rejects the image and 502 for any other error, and logs the details on the server.

In a new project: `gem install rails && rails new app && cd app && bundle add shrinkee`

```ruby
class UploadsController < ApplicationController
  SHRINKEE = Shrinkee::Client.new(ENV.fetch('SHRINKEE_API_KEY'))

  def create
    image = params[:image]
    return refuse('Send an image in the field "image"', 400) unless image
    return refuse('The image is larger than 50 MiB', 413) if image.size > 50.megabytes

    send_optimized(image)
  rescue Shrinkee::ApiError => e
    Rails.logger.error("#{e.status} #{e.code}: #{e.message}")
    refuse('The image could not be processed', [413, 422].include?(e.status) ? e.status : 502)
  end

  private

  def send_optimized(image)
    result = SHRINKEE.optimize(image.tempfile, format: 'webp')
    send_data result.data, type: result.content_type, disposition: 'inline'
  end

  def refuse(message, status)
    render json: { error: message }, status: status
  end
end
```

Route: `post "/upload", to: "uploads#create"`.

This is a minimal example. Anyone who can reach the endpoint can use up your API budget. Before you make it public, require a sign-in or add rate limiting. Each image is held in memory while it is processed, so also limit how many uploads run at once.

### Handle errors

The SDK raises API errors as `Shrinkee::ApiError`.

```ruby
begin
  client.optimize('photo.jpg', format: 'webp')
rescue Shrinkee::ApiError => e
  if e.status == 402
    warn 'API billing or a card is needed: https://shrinkee.com/dashboard/billing'
  else
    warn "#{e.status} #{e.code}: #{e.message} (request #{e.request_id})"
  end
end
```

### Set a time limit or cancel

The default timeout for one attempt is 60 seconds. Use this instead of the client above.

```ruby
client = Shrinkee::Client.new(ENV.fetch('SHRINKEE_API_KEY'), timeout: 20) # seconds, one attempt
```

Leaving the `process_many` loop with `break` ends the run and the requests that are still running.

## API

### Client

To set your own values, create the client like this instead of the client above.

```ruby
client = Shrinkee::Client.new(
  ENV.fetch('SHRINKEE_API_KEY'),
  timeout: 60, # seconds for one attempt
  max_retries: 2 # extra attempts; without it process_many uses 5
)
```

### Methods

| Method | Returns | What it does |
| --- | --- | --- |
| `optimize(file, **options)` | `ImageResult` | Compress an image, or convert it to another format |
| `process(file, **options)` | `ImageResult` | The same as `optimize` |
| `resize(file, **options)` | `ImageResult` | Resize an image, and optionally convert it |
| `process_many(files, operation: "optimize", concurrency: 4, **options)` | `Enumerator` of `FileResult` | Process many images, one request each. Results arrive in the order they finish |
| `whoami` | `Whoami` | Show which workspace the key belongs to. A quick way to test a key |

`file` is a path, a binary string (what `File.binread` returns), or any IO. Every other string is read as a path.

### Options

| Option | Used by | Meaning |
| --- | --- | --- |
| `format` | all | `webp`, `avif`, `jpeg`, `png`, or `jxl`. Default: the input format; HEIC, TIFF, and GIF become JPEG |
| `quality` | all | 1 to 100, default 75. PNG is lossless and ignores it. JPEG XL is lossless at 100 |
| `max_width`, `max_height` | `optimize` | Maximum width and height in pixels. An image already within both limits isn't resized |
| `width`, `height` | `resize` | Target size in pixels. At least one is required |
| `resize_mode` | `resize` | `fit` (default) keeps the image inside the box. `cover` fills the box, so one side can be longer than requested |
| `idempotency_key` | single calls | Your own key for this job, 8 to 128 characters. Default: a new key for each call |

`contain` and `inside` do the same as `fit`; `outside` does the same as `cover`. No mode crops the image.

### Result

| Field | Type | Meaning |
| --- | --- | --- |
| `data` | `String` | The image, a binary string |
| `content_type` | `String` | For example `image/webp` |
| `original_kept` | `true` or `false` | `true` when the original came back and was not billed |
| `request_id` | `String` or `nil` | Include it when you contact support |

Each `FileResult` has `id`, `ok`, `result` and `error`. `id` is the path, or your own when you pass `[id, file]`.

### Errors

`Shrinkee::ApiError` has `status`, `code`, `message`, `details`, `retry_after`, and `request_id`. The most common errors:

| Status | Code | Why | What to do |
| --- | --- | --- | --- |
| 401 | `E_AUTH_INVALID_API_KEY`, `MISSING_API_KEY` | The key is wrong, revoked, or empty | Check `SHRINKEE_API_KEY` |
| 402 | `API_FREE_LIMIT_REACHED` | The 100 free images of the month are used | [Turn on API billing](https://shrinkee.com/dashboard/api), or wait for the next month |
| 402 | `API_SUBSCRIPTION_REQUIRED` | The workspace has no API billing and no free images | [Turn it on](https://shrinkee.com/dashboard/api) |
| 403 | `API_EMAIL_NOT_CONFIRMED` | Free images wait for the e-mail address to be confirmed | [Send the mail again](https://shrinkee.com/dashboard/api) |
| 402 | `PAYMENT_METHOD_REQUIRED` | There is no card on file | [Add one](https://shrinkee.com/dashboard/billing) |
| 409 | `IDEMPOTENCY_KEY_REUSED` | You already used this key for a different file or different options | Use a new key |
| 413 | `HTTP_LIMIT_EXCEEDED` | The file or its dimensions are too large | See [Limits](#limits) |
| 422 | `HTTP_DECODE_FAILED`, `HTTP_INVALID_IMAGE` | The file isn't an image we can read | Check the file |
| 429 | `SERVER_BUSY`, `MINUTE_CAP_REACHED`, `HOURLY_CAP_REACHED` | The service is busy, or the workspace reached its limit per minute or hour | Retried for you |
| 429 | `DAILY_CAP_REACHED` | The workspace reached its daily image limit | Try again after midnight UTC |
| 503 | `TIME_LIMIT`, `HTTP_INTERNAL` | Processing took too long, or the service had a problem | Retried for you |
| 0 | `NETWORK_ERROR` | No response arrived, or the time limit was reached | Retried for you |
| — | `ABORTED_AFTER_FATAL` | `process_many` stopped before it started this file, because an earlier error affects every file | Fix that error, then process this file again |

All codes: [error reference](https://shrinkee.com/docs/errors).

## Retries and billing

- HTTP 429, HTTP 503, and network errors are retried: up to 2 more times for a single call, and up to 5 more times per file in `process_many`. If the API sends `Retry-After`, the SDK waits that long. `whoami` is never retried.
- Every call has an `Idempotency-Key`, and its retries reuse it. That's why the same job isn't billed twice.
- The API remembers an `Idempotency-Key` for 7 days. Within that time, repeating a call with the same key, file, and options counts as the same job and isn't billed again. Reusing the key with a different file or different options returns 409.
- Set your own key if your program might repeat the whole job, for example after a restart:

```ruby
client.optimize('photo.jpg', format: 'webp', idempotency_key: 'product-1042-main')
```

- You pay only when an image gets smaller, is converted, or is resized. Failed images and returned originals are free.
- `process_many` doesn't start new files after a 401, 402, or 403, or `DAILY_CAP_REACHED`. The remaining files come back with the code `ABORTED_AFTER_FATAL` and aren't billed.

## Limits

| Limit | Value |
| --- | --- |
| File | 50 MiB |
| Dimensions | 33,554,432 pixels in total (about 5800 × 5800), 16,384 pixels per side |
| Processing time | 30 seconds per image |
| `process_many` concurrency | 1 to 16, default 4 |
| Images per workspace | 10,000 per minute, 100,000 per hour, 1,000,000 per day |

iPhone photos of 12 or 24 megapixels fit. A 48-megapixel photo is too large and isn't billed. For a GIF, only the first frame is used. See all [limits](https://shrinkee.com/docs/api/limits).

## Pricing

100 images a month free, no card. After that from 5 USD a month, 2.95 USD per 1,000 images. Prices are graduated. A payment card is needed only for API billing. Details on [shrinkee.com/pricing](https://shrinkee.com/pricing).

## Help

- **Documentation:** [Ruby](https://shrinkee.com/docs/sdk/ruby), [API reference](https://shrinkee.com/docs/api), [changelog](https://github.com/kodee-systems/shrinkee-ruby/blob/main/CHANGELOG.md)
- **Bugs in this SDK:** [open an issue](https://github.com/kodee-systems/shrinkee-ruby/issues) and include the request ID. Never post your API key.
- **Account and billing:** [support@shrinkee.com](mailto:support@shrinkee.com)
- **Security problems:** follow [SECURITY.md](https://github.com/kodee-systems/shrinkee-ruby/blob/main/SECURITY.md). Don't report them in a public issue.
- **Contributing:** see [CONTRIBUTING.md](https://github.com/kodee-systems/shrinkee-ruby/blob/main/CONTRIBUTING.md)

## License

[MIT](https://github.com/kodee-systems/shrinkee-ruby/blob/main/LICENSE). Shrinkee is developed by [Kodee](https://www.kodeedev.com).
