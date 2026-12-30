# frozen_string_literal: true

require 'test_helper'
require 'pp'
require 'tmpdir'

class RequestsTest < StubTest
  def test_process_returns_the_image
    Dir.mktmpdir do |folder|
      path = File.join(folder, 'photo.png')
      File.binwrite(path, 'png-bytes')
      assert_equal ['ok-image', 'image/webp', 'req_test', false], client.process(path).to_a
    end
  end

  def test_process_sends_the_key_to_its_path
    client.process('x'.b)
    assert_equal '/v1/process', stub.calls[0].path
    assert_equal 'Bearer test-key', stub.calls[0].headers['authorization']
  end

  def test_process_sends_the_file_and_the_fields
    client.process('png-bytes'.b, format: 'webp', quality: 80, max_width: 640, max_height: 480)
    expected = { 'file' => 'png-bytes', 'format' => 'webp', 'quality' => '80', 'max_width' => '640',
                 'max_height' => '480' }
    assert_equal expected, stub.form(0)
  end

  def test_resize_sends_its_fields
    client.resize('stream'.b, width: 320, height: 240, resize_mode: 'cover', format: 'jpeg', quality: 70)
    assert_equal '/v1/resize', stub.calls[0].path
    assert_equal 'cover', stub.form(0)['resize_mode']
  end

  def test_optimize_has_its_own_path
    client.optimize('raw'.b, format: 'jxl')
    assert_equal '/v1/optimize', stub.calls[0].path
    assert_equal 'jxl', stub.form(0)['format']
  end

  def test_quality_outside_its_bounds_is_refused
    [0, 101].each { |quality| assert_code('INVALID_REQUEST') { client.process('x'.b, quality: quality) } }
    assert_empty stub.calls
  end

  def test_original_kept
    stub.script << { status: 200, body: 'png-bytes', type: 'image/png', original_kept: true }
    result = client.process('png-bytes'.b)
    assert_equal ['png-bytes', 'image/png', 'req_test', true], result.to_a
  end

  def test_whoami
    stub.script << { status: 200, body: JSON.generate(userId: 'u', workspaceId: 'ws_1') }
    assert_equal 'ws_1', client.whoami.workspace_name
  end

  def test_whoami_is_a_get_without_an_idempotency_key
    stub.script << { status: 200, body: '{}' }
    client.whoami
    assert_equal 'GET', stub.calls[0].verb
    refute_includes stub.calls[0].headers, 'idempotency-key'
  end

  def test_the_key_is_never_printed
    printed = client
    refute_includes printed.inspect, 'test-key'
    refute_includes printed.pretty_inspect, 'test-key'
    refute_includes printed.to_s, 'test-key'
  end
end
