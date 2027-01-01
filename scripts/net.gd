class_name Net
## Helps when one computer can't make a connection that others can.

## Godot trusts the certificates that came with the computer, and an old one's list can lack newer ones.
## This is Mozilla's list, from https://curl.se/docs/caextract.html.
static var bundle := "res://certs/ca-bundle.crt"

static func certificates() -> X509Certificate:
	return load(bundle)

static func host_of(url: String) -> String:
	return url.get_slice("://", 1).get_slice("/", 0).get_slice(":", 0)

## What went wrong, for a failed HTTPRequest result.
static func why(result: int, host: String) -> String:
	match result:
		HTTPRequest.RESULT_CANT_RESOLVE:
			return "%s couldn't be looked up. Check the internet connection. If websites open, a DNS filter or security app may be blocking this address." % host
		HTTPRequest.RESULT_CANT_CONNECT, HTTPRequest.RESULT_TIMEOUT:
			return "%s didn't answer. A firewall, security app, VPN or network that needs a proxy may be blocking Bridge Scorer." % host
		HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR:
			return "A secure connection to %s couldn't be made. This computer's clock says %s: if that is wrong, put it right. Otherwise a security app, VPN or the network may be inspecting secure connections." % [host, Time.get_datetime_string_from_system(false, true).left(16)]
	return "The connection to %s was cut off. It will be tried again." % host
