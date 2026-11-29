require 'test_helper'
require 'dummy_source'
require 'sup'

module Redwood

class TestForwardMode < Minitest::Test
  def setup
    $config = {
      :editor => "false",
    }
    @path = Dir.mktmpdir
    HookManager.init File.join(@path, "hooks")
    @out = File.open File::NULL, "w"
    @inp = File.open File::NULL, "r"
    @screen = Ncurses.newterm "dumb", @out, @inp
    BufferManager.init
    account = {
      :name => +"test",
      :email => +"sender@example.invalid",
      :sendmail => "/bin/false",
    }
    AccountManager.init :default => account
    CryptoManager.init
    SourceManager.init
    @source = DummySource.new("sup-test://test_forward_mode")
    SourceManager.instance.add_source @source
  end

  def teardown
    ObjectSpace.each_object(Class).select {|a| a < Singleton}.each do |klass|
      klass.deinstantiate! unless klass == Logger
    end
    Ncurses.delscreen @screen
    @inp.close
    @out.close
    FileUtils.rm_r @path
    $config = nil
  end

  def test_basic_message
    @source.messages = [ fixture_path("simple-message.eml") ]
    message = Message.build_from_source @source, 0
    opts = {
      :to => [],
      :message => message,
    }
    expected_buffer_title = "Forwarding Re: Test message subject"
    mode = nil
    stub(BufferManager.instance).spawn(expected_buffer_title, is_a(ForwardMode)) { |_, m| mode = m }
    ForwardMode.spawn_nicely opts
    assert_equal "Fwd: Re: Test message subject", mode.header["Subject"]
    expected_body_lines = [
      "--- Begin forwarded message from Fake Sender ---",
      "From: Fake Sender <fake_sender@example.invalid>",
      "To: Fake Receiver <fake_receiver@localhost>",
      "Date: Sun, 09 Dec 2007 21:48:19 +0200",
      "Subject: Re: Test message subject",
      "",
      "Test message!",
      "--- End forwarded message ---",
    ]
    assert_equal expected_body_lines, mode.body
  end

  def test_message_with_attachment
    @source.messages = [ fixture_path("pdf-attachment.eml") ]
    message = Message.build_from_source @source, 0
    opts = {
      :to => [],
      :message => message,
    }
    mode = nil
    stub(BufferManager.instance).spawn(/^Forwarding /, is_a(ForwardMode)) { |_, m| mode = m }
    ForwardMode.spawn_nicely opts
    expected_body_lines = [
      "--- Begin forwarded message from Fake Sender ---",
      "From: Fake Sender <fake_sender@example.invalid>",
      "To: Fake Receiver <fake_receiver@localhost>",
      "Date: Sun, 29 Nov 2026 18:38:48 +1100",
      "Subject: test message with PDF attachment",
      "",
      "This is the body.",
      "--- End forwarded message ---",
    ]
    assert_equal expected_body_lines, mode.body
    assert_equal 1, mode.instance_variable_get(:@attachments).length
    attachment = mode.instance_variable_get(:@attachments)[0]
    assert_equal "attachment; filename=\"minimal.pdf\"", attachment.header["Content-Disposition"]
    assert_equal "application/pdf; name=\"minimal.pdf\"", attachment.header["Content-Type"]
    assert_equal "base64", attachment.header["Content-Transfer-Encoding"]
    assert_equal 432, attachment.body.bytesize
  end
end

end
