# frozen_string_literal: true

require 'json'
require 'socket'

# A local HTTP server that records each call and answers from +script+, then with an image.
class StubApi
  Call = Struct.new(:verb, :path, :headers, :body, keyword_init: true)

  attr_reader :url, :calls, :script, :most_at_once, :connections
  attr_accessor :delay, :on_call, :keep_alive

  def self.error(status, code, message = code, **extra)
    { status: status, body: JSON.generate(error: { code: code, message: message, details: {} }), **extra }
  end

  def initialize
    @server = TCPServer.new('127.0.0.1', 0)
    @url = "http://127.0.0.1:#{@server.addr[1]}"
    @calls = []
    @script = []
    @at_once = @most_at_once = @delay = @connections = 0
    @lock = Mutex.new
    @accept = Thread.new { accept }
  end

  def close
    @server.close
    @accept.kill
  end

  # The text fields and the file of one multipart call.
  def form(index)
    call = calls.fetch(index)
    marker = call.headers['content-type'].split('boundary=').last
    parts = call.body.split("--#{marker}".b).filter_map { |part| part.split("\r\n\r\n", 2) if part.include?('name=') }
    parts.to_h { |head, data| [head[/name="([^"]+)"/, 1], data.delete_suffix("\r\n")] }
  end

  private

  def accept
    loop { Thread.new(@server.accept) { |socket| serve(socket) } }
  rescue IOError
    nil
  end

  def serve(socket)
    @lock.synchronize { @connections += 1 }
    loop do
      answer(socket)
      break unless keep_alive && !socket.eof?
    end
  rescue IOError, SystemCallError
    nil
  ensure
    socket.close
  end

  def answer(socket)
    reply = record(read_call(socket))
    sleep(delay)
    write(socket, reply)
    @lock.synchronize { @at_once -= 1 }
  end

  def record(call)
    @lock.synchronize do
      @at_once += 1
      @most_at_once = [@most_at_once, @at_once].max
      @calls << call
      on_call&.call
      script[calls.size - 1] || { status: 200, body: 'ok-image', type: 'image/webp' }
    end
  end

  def read_call(socket)
    method, path, = socket.gets("\r\n").split
    headers = {}
    while (line = socket.gets("\r\n").chomp) != ''
      name, value = line.split(': ', 2)
      headers[name.downcase] = value
    end
    body = socket.read(headers['content-length'].to_i).to_s.b
    Call.new(verb: method, path: path, headers: headers, body: body)
  end

  def write(socket, reply)
    body = reply[:body].b
    head = ["HTTP/1.1 #{reply[:status]} Status", "Content-Length: #{body.bytesize}",
            "Connection: #{keep_alive ? 'keep-alive' : 'close'}",
            "Content-Type: #{reply.fetch(:type, 'application/json')}", 'X-Request-Id: req_test']
    head << "Retry-After: #{reply[:retry]}" if reply.key?(:retry)
    head << 'X-Shrinkee-Result: original-kept' if reply[:original_kept]
    socket.write("#{head.join("\r\n")}\r\n\r\n")
    write_body(socket, body, reply[:pause])
  end

  # All at once, or with +pause+ one byte at a time.
  def write_body(socket, body, pause)
    return socket.write(body) unless pause

    body.each_char do |byte|
      sleep(pause)
      socket.write(byte)
    end
  end
end
