require 'test_helper'

require 'dav4rack/resources/file_resource'

require_relative 'generic_resource_tests'

class FileResourceTest < DAV4RackIntegrationTest
  include GenericResourceTests

  # sibling of the root directory whose path starts with the path of the root
  OUTSIDE_ROOT = "#{DOC_ROOT}-private"

  def setup
    super
    FileUtils.mkdir_p(OUTSIDE_ROOT)
    File.write(File.join(OUTSIDE_ROOT, 'secret'), 'secret')
    @handler = DAV4Rack::Handler.new(root: DOC_ROOT,
                                     resource_class: ::DAV4Rack::FileResource)
  end

  def teardown
    super
    FileUtils.rm_rf(OUTSIDE_ROOT)
  end

  # these do not access the file system
  FILELESS_METHODS = %w(POST OPTIONS UNLOCK)

  REQUEST_BODIES = {
    'PUT' => 'changed',
    'PROPPATCH' => <<-XML
<?xml version="1.0" encoding="utf-8" ?>
<propertyupdate xmlns="DAV:"><set><prop><foo xmlns="bar">baz</foo></prop></set></propertyupdate>
    XML
  }

  (METHODS - FILELESS_METHODS).each do |method|
    define_method "test_should_deny_#{method.downcase}_outside_of_root" do
      %w(secret missing).each do |name|
        request_encoded method, "/%2e%2e/htdocs-private/#{name}",
          'HTTP_DESTINATION' => '/copy', :input => REQUEST_BODIES[method].to_s
        assert_response :forbidden
      end
      assert_outside_root_unchanged
      refute File.exist?(File.join(DOC_ROOT, 'copy'))
    end
  end

  def test_should_deny_access_to_parent_of_root
    %w(GET PROPFIND DELETE).each do |method|
      request_encoded method, '/%2e%2e/'
      assert_response :forbidden
    end
    assert_outside_root_unchanged
  end

  %w(COPY MOVE).each do |method|
    define_method "test_should_deny_#{method.downcase}_to_destination_outside_of_root" do
      create_test_file
      %w(secret new).each do |name|
        request_encoded method, '/test',
          'HTTP_DESTINATION' => "/%2e%2e/htdocs-private/#{name}"
        assert_response :forbidden
      end
      assert_outside_root_unchanged
      assert_equal 'body', File.read(File.join(DOC_ROOT, 'test'))
    end
  end

  def test_should_allow_encoded_parent_segments_inside_of_root
    create_test_file
    request_encoded 'GET', '/foo/%2e%2e/test'
    assert_response :ok
    assert_equal 'body', @response.body
  end

  # RFC 4918 does not define a Depth header for PROPPATCH
  def test_should_proppatch_only_the_requested_resource
    create_test_collection_with_file
    [{}, { 'HTTP_DEPTH' => 'infinity' }, { 'HTTP_DEPTH' => '1' }].each do |env|
      proppatch '/folder', input: REQUEST_BODIES['PROPPATCH'], env: env
      hrefs = multistatus_response('/d:href').map { |href| URI(href.text).path }
      assert_equal ['/folder/'], hrefs, env.inspect
    end
  end

  def test_should_serve_file_system_root
    create_test_file
    @handler = DAV4Rack::Handler.new(root: '/',
                                     resource_class: ::DAV4Rack::FileResource)
    get "#{DOC_ROOT}/test"
    assert_response :ok
    assert_equal 'body', @response.body
  end

  def test_should_set_prop_without_namespace
    xml = <<-XML
<?xml version="1.0" encoding="utf-8" ?>
<propertyupdate xmlns="DAV:"><set><prop><nonamespace xmlns="">randomvalue</nonamespace></prop></set></propertyupdate>
    XML

    proppatch '/', input: xml
    assert_response 207

    assert response = response_xml.xpath('//d:multistatus/d:response').first
    assert propstat = response.xpath('//d:propstat').first
    assert propstat.xpath('//d:prop/nonamespace').first
    assert_match(/200 OK/, propstat.xpath('//d:status').first.text)


    propfind '/',  env: {'HTTP_DEPTH' => '0'}, input: <<-PROPFIND
<?xml version="1.0" encoding="utf-8"?>
<propfind xmlns="DAV:"><prop>
<nonamespace xmlns=""/>
</prop></propfind>
    PROPFIND

    assert_response 207

    assert response = response_xml.xpath('//d:multistatus/d:response').first
    assert propstat = response.xpath('//d:propstat').first
    assert_equal 'randomvalue', propstat.xpath('//d:prop/nonamespace').text
    assert_match(/200 OK/, propstat.xpath('//d:status').first.text)

  end

  private

  def create_test_collection_with_file
    mkcol '/folder'
    assert_response :created
    put '/folder/child', input: 'body'
    assert_response :created
  end

  # sends the path as is, #request would encode the percent signs
  def request_encoded(method, path, env = {})
    @response = Rack::MockRequest.new(@handler).request(method, path, env)
  end

  def create_test_file
    File.write(File.join(DOC_ROOT, 'test'), 'body')
  end

  def assert_outside_root_unchanged
    assert_equal %w(secret), Dir.children(OUTSIDE_ROOT)
    assert_equal 'secret', File.read(File.join(OUTSIDE_ROOT, 'secret'))
  end

end


