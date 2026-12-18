#!/usr/bin/env ruby
# Signing chores against the App Store Connect API.
#
#   asc.rb certificate DIR   make one distribution certificate; writes key.pem,
#                            cert.cer.b64 and cert.id into DIR. Run once.
#   asc.rb profiles          make fresh App Store profiles for the app, widget
#                            and Watch app and install them. Needs BUNDLE_ID
#                            and CERT_ID.
#   asc.rb team              print the team id, read from an existing App ID
#   asc.rb list FILE         write the ids of all certificates to FILE
#   asc.rb new FILE          revoke development certificates not listed in FILE
#
# Reads KEY_ID, ISSUER and KEY_P8 from the environment. Never prints a
# certificate's name: names can hold a person's name.
require "json"
require "net/http"
require "openssl"
require "fileutils"

API = "https://api.appstoreconnect.apple.com"
DEV = %w[DEVELOPMENT IOS_DEVELOPMENT].freeze
# Bundle id suffix => profile name. The workflow passes the same names to Xcode.
PROFILES = { "" => "Salat App Store", ".widget" => "Salat Widget App Store", ".watchkitapp" => "Salat Watch App Store",
             ".watchkitapp.complication" => "Salat Complication App Store" }.freeze

def b64(s) = [s].pack("m0").tr("+/", "-_").delete("=")

def token
  key = OpenSSL::PKey.read(ENV.fetch("KEY_P8"))
  head = { alg: "ES256", kid: ENV.fetch("KEY_ID"), typ: "JWT" }
  now = Time.now.to_i
  body = { iss: ENV.fetch("ISSUER"), iat: now, exp: now + 600, aud: "appstoreconnect-v1" }
  input = "#{b64(head.to_json)}.#{b64(body.to_json)}"
  der = key.sign(OpenSSL::Digest.new("SHA256"), input)
  r, s = OpenSSL::ASN1.decode(der).value.map { |n| n.value.to_s(2).rjust(32, "\0")[-32..] }
  "#{input}.#{b64(r + s)}"
end

def call(method, url, payload = nil)
  uri = URI(url)
  req = method.new(uri)
  req["Authorization"] = "Bearer #{token}"
  if payload
    req["Content-Type"] = "application/json"
    req.body = payload.to_json
  end
  res = Net::HTTP.start(uri.host, uri.port, use_ssl: true) { |h| h.request(req) }
  unless res.code.start_with?("2")
    detail = (JSON.parse(res.body).fetch("errors", []).map { |e| e["detail"] }.compact.join("; ") rescue "")
    abort "App Store Connect answered #{res.code} to #{method::METHOD} #{uri.path}. #{detail}"
  end
  res.body.to_s.empty? ? {} : JSON.parse(res.body)
end

def all(url)
  out = []
  while url
    page = call(Net::HTTP::Get, url)
    out.concat(page.fetch("data"))
    url = page.dig("links", "next")
  end
  out
end

def certificate(dir)
  FileUtils.mkdir_p(dir)
  key = OpenSSL::PKey::RSA.new(2048)
  csr = OpenSSL::X509::Request.new
  csr.version = 0
  csr.subject = OpenSSL::X509::Name.new([["CN", "Salat distribution"]])
  csr.public_key = key.public_key
  csr.sign(key, OpenSSL::Digest.new("SHA256"))
  made = call(Net::HTTP::Post, "#{API}/v1/certificates",
              { data: { type: "certificates", attributes: { certificateType: "DISTRIBUTION", csrContent: csr.to_pem } } })
  File.write(File.join(dir, "key.pem"), key.to_pem, perm: 0o600)
  File.write(File.join(dir, "cert.cer.b64"), made.dig("data", "attributes", "certificateContent"))
  File.write(File.join(dir, "cert.id"), made.dig("data", "id"))
  puts "made a distribution certificate, valid until #{made.dig("data", "attributes", "expirationDate")}"
end

def profiles
  base = ENV.fetch("BUNDLE_ID")
  cert = ENV.fetch("CERT_ID")
  dirs = ["Library/MobileDevice/Provisioning Profiles", "Library/Developer/Xcode/UserData/Provisioning Profiles"]
           .map { |d| File.join(Dir.home, d) }
  dirs.each { |d| FileUtils.mkdir_p(d) }
  PROFILES.each do |suffix, name|
    bundle = all("#{API}/v1/bundleIds?filter[identifier]=#{base}#{suffix}&limit=200")
               .find { |b| b.dig("attributes", "identifier") == "#{base}#{suffix}" }
    abort "No App ID for the app#{suffix} yet. Run the workflow once with \"register\" ticked." unless bundle
    # A profile is a snapshot of the App ID's capabilities, so remake it each time.
    all("#{API}/v1/profiles?filter[name]=#{URI.encode_www_form_component(name)}&limit=200")
      .select { |p| p.dig("attributes", "name") == name }
      .each { |p| call(Net::HTTP::Delete, "#{API}/v1/profiles/#{p.fetch("id")}") }
    made = call(Net::HTTP::Post, "#{API}/v1/profiles", { data: {
      type: "profiles",
      attributes: { name: name, profileType: "IOS_APP_STORE" },
      relationships: {
        bundleId: { data: { type: "bundleIds", id: bundle.fetch("id") } },
        certificates: { data: [{ type: "certificates", id: cert }] },
      },
    } })
    attrs = made.fetch("data").fetch("attributes")
    dirs.each { |d| File.binwrite(File.join(d, "#{attrs.fetch("uuid")}.mobileprovision"), attrs.fetch("profileContent").unpack1("m")) }
    puts "installed profile \"#{name}\""
  end
end

def dev?(c) = DEV.include?(c.dig("attributes", "certificateType"))

case ARGV[0]
when "certificate"
  certificate(ARGV.fetch(1))
when "complication"
  identifier = ENV.fetch("BUNDLE_ID") + ".watchkitapp.complication"
  unless all("#{API}/v1/bundleIds?filter[identifier]=#{identifier}").any? { |b| b.dig("attributes", "identifier") == identifier }
    call(Net::HTTP::Post, "#{API}/v1/bundleIds", { data: {
      type: "bundleIds", attributes: { identifier: identifier, name: "Salah Watch Complication", platform: "IOS" }
    } })
  end
when "profiles"
  profiles
when "team"
  puts all("#{API}/v1/bundleIds?limit=1").first&.dig("attributes", "seedId") || abort("No App ID on the account to read the team id from.")
when "list"
  File.write(ARGV.fetch(1), all("#{API}/v1/certificates?limit=200").map { |c| c.fetch("id") }.join("\n"))
when "new"
  before = File.exist?(ARGV.fetch(1)) ? File.read(ARGV[1]).split("\n") : nil
  if before
    extra = all("#{API}/v1/certificates?limit=200").select { |c| dev?(c) && !before.include?(c.fetch("id")) }
    extra.each { |c| call(Net::HTTP::Delete, "#{API}/v1/certificates/#{c.fetch("id")}") }
    puts "revoked #{extra.size} development certificate(s)"
  else
    puts "no list from before the build; nothing revoked"
  end
else
  abort "usage: asc.rb certificate DIR | complication | profiles | team | list FILE | new FILE"
end
