require 'test_helper'
require 'dav4rack/resources/file_resource'

class ControllerTest < DAV4RackTest

  class ReportController < DAV4Rack::Controller
    private

    def report
      DAV4Rack::HTTPStatus::OK
    end
  end

  def test_should_refuse_methods_without_handler
    %w(SEARCH REPORT PATCH).each do |method|
      response = call method
      assert_equal 405, response.status, method
      assert_equal 'OPTIONS,HEAD,GET,PUT,POST,DELETE,PROPFIND,PROPPATCH,MKCOL,COPY,MOVE,LOCK,UNLOCK',
        response['Allow'], method
    end
  end

  def test_should_not_call_other_ruby_methods
    %w(BINDING INSPECT AUTHENTICATE SETUP_RESOURCE).each do |method|
      assert_equal 405, call(method).status, method
    end
  end

  def test_should_call_report_handler_of_subclass
    response = call 'REPORT', ReportController
    assert_equal 200, response.status
  end

  def test_should_refuse_destination_outside_of_script_name
    %w(COPY MOVE).each do |method|
      assert_equal 502, call(method, env: { 'HTTP_DESTINATION' => '/other/foo' }).status, method
      assert_equal 400, call(method, env: { 'HTTP_DESTINATION' => '/dav/%ff' }).status, method
    end
  end

  private

  def call(method, controller_class = DAV4Rack::Controller, env: {})
    response = Rack::Response.new
    request = DAV4Rack::Request.new env_for(method, '/', env.merge('SCRIPT_NAME' => '/dav'))
    controller_class.new(
      request, response, root: __dir__, resource_class: DAV4Rack::FileResource
    ).process
    response
  end

end
