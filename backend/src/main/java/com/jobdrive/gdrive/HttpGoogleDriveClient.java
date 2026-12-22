package com.jobdrive.gdrive;

import java.io.ByteArrayOutputStream;
import java.net.URI;
import java.net.URLEncoder;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.util.Base64;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.stream.Collectors;

import org.springframework.stereotype.Component;

import com.jobdrive.config.PlatformProperties;

import tools.jackson.databind.JsonNode;
import tools.jackson.databind.json.JsonMapper;

/** Google's REST endpoints over the JDK HTTP client, so no Google library is needed. */
@Component
class HttpGoogleDriveClient implements GoogleDriveClient {

	private static final String AUTH = "https://accounts.google.com/o/oauth2/v2/auth";
	private static final String TOKEN = "https://oauth2.googleapis.com/token";
	private static final String REVOKE = "https://oauth2.googleapis.com/revoke";
	private static final String FILES = "https://www.googleapis.com/drive/v3/files";
	private static final String UPLOAD = "https://www.googleapis.com/upload/drive/v3/files?uploadType=multipart&fields=id";

	private final PlatformProperties.Google google;
	private final JsonMapper json = JsonMapper.builder().build();
	private final HttpClient http = HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(10)).build();

	HttpGoogleDriveClient(PlatformProperties props) {
		this.google = props.google();
	}

	@Override
	public String consentUrl(String state, String redirectUri) {
		return AUTH + "?" + form(Map.of("client_id", google.clientId(), "redirect_uri", redirectUri, "response_type",
				"code", "scope", SCOPES, "access_type", "offline", "prompt", "consent", "include_granted_scopes", "true",
				"state", state));
	}

	@Override
	public Tokens exchange(String code, String redirectUri) {
		JsonNode t = postForm(TOKEN, Map.of("code", code, "client_id", google.clientId(), "client_secret",
				google.clientSecret(), "redirect_uri", redirectUri, "grant_type", "authorization_code"));
		String refresh = text(t, "refresh_token");
		if (refresh == null) {
			throw new DriveException("Google didn't grant offline access. Try connecting again.", true);
		}
		return new Tokens(refresh, text(t, "access_token"), emailFromIdToken(text(t, "id_token")));
	}

	@Override
	public String accessToken(String refreshToken) {
		return text(postForm(TOKEN, Map.of("refresh_token", refreshToken, "client_id", google.clientId(),
				"client_secret", google.clientSecret(), "grant_type", "refresh_token")), "access_token");
	}

	@Override
	public Folder createFolder(String accessToken, String name) {
		String body = json.writeValueAsString(Map.of("name", name, "mimeType", "application/vnd.google-apps.folder"));
		JsonNode f = send(HttpRequest.newBuilder(URI.create(FILES + "?fields=id,webViewLink"))
			.header("Authorization", "Bearer " + accessToken)
			.header("Content-Type", "application/json")
			.POST(HttpRequest.BodyPublishers.ofString(body)));
		return new Folder(text(f, "id"), text(f, "webViewLink"));
	}

	@Override
	public String upload(String accessToken, String folderId, String name, String mime, byte[] bytes,
			String description) {
		Map<String, Object> meta = new LinkedHashMap<>();
		meta.put("name", name);
		meta.put("parents", List.of(folderId));
		meta.put("description", description);
		String boundary = "jobdrives-" + UUID.randomUUID();
		var out = new ByteArrayOutputStream();
		out.writeBytes(("--" + boundary + "\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n"
				+ json.writeValueAsString(meta) + "\r\n--" + boundary + "\r\nContent-Type: " + mime + "\r\n\r\n")
			.getBytes(StandardCharsets.UTF_8));
		out.writeBytes(bytes);
		out.writeBytes(("\r\n--" + boundary + "--").getBytes(StandardCharsets.UTF_8));
		JsonNode f = send(HttpRequest.newBuilder(URI.create(UPLOAD))
			.header("Authorization", "Bearer " + accessToken)
			.header("Content-Type", "multipart/related; boundary=" + boundary)
			.timeout(Duration.ofSeconds(60))
			.POST(HttpRequest.BodyPublishers.ofByteArray(out.toByteArray())));
		return text(f, "id");
	}

	@Override
	public byte[] download(String accessToken, String fileId) {
		HttpResponse<byte[]> res = exchange(file(accessToken, fileId, "?alt=media").GET(),
				HttpResponse.BodyHandlers.ofByteArray());
		if (res.statusCode() >= 400) {
			throw failure(res.statusCode(), new String(res.body(), StandardCharsets.UTF_8));
		}
		return res.body();
	}

	@Override
	public void delete(String accessToken, String fileId) {
		HttpResponse<String> res = exchange(file(accessToken, fileId, "").DELETE(), HttpResponse.BodyHandlers.ofString());
		if (res.statusCode() >= 400 && res.statusCode() != 404) {
			throw failure(res.statusCode(), res.body());
		}
	}

	private static HttpRequest.Builder file(String accessToken, String fileId, String query) {
		return HttpRequest.newBuilder(URI.create(FILES + "/" + URLEncoder.encode(fileId, StandardCharsets.UTF_8) + query))
			.header("Authorization", "Bearer " + accessToken);
	}

	@Override
	public void revoke(String refreshToken) {
		try {
			postForm(REVOKE, Map.of("token", refreshToken));
		}
		catch (DriveException e) {
			// Already revoked or expired: nothing more to do.
		}
	}

	private JsonNode postForm(String url, Map<String, String> fields) {
		return send(HttpRequest.newBuilder(URI.create(url))
			.header("Content-Type", "application/x-www-form-urlencoded")
			.POST(HttpRequest.BodyPublishers.ofString(form(fields))));
	}

	private JsonNode send(HttpRequest.Builder req) {
		HttpResponse<String> res = exchange(req, HttpResponse.BodyHandlers.ofString());
		String body = res.body() == null ? "" : res.body();
		if (res.statusCode() >= 400) {
			throw failure(res.statusCode(), body);
		}
		return body.isBlank() ? json.createObjectNode() : json.readTree(body);
	}

	private static DriveException failure(int status, String body) {
		boolean auth = status == 401 || body.contains("invalid_grant");
		return new DriveException("Google answered " + status + ": " + body.substring(0, Math.min(200, body.length())), auth);
	}

	private <T> HttpResponse<T> exchange(HttpRequest.Builder req, HttpResponse.BodyHandler<T> body) {
		try {
			return http.send(req.timeout(Duration.ofSeconds(60)).build(), body);
		}
		catch (java.io.IOException e) {
			throw new DriveException("Couldn't reach Google: " + e.getMessage(), false);
		}
		catch (InterruptedException e) {
			Thread.currentThread().interrupt();
			throw new DriveException("Interrupted", false);
		}
	}

	private String emailFromIdToken(String idToken) {
		if (idToken == null) {
			return null;
		}
		String[] parts = idToken.split("\\.");
		if (parts.length < 2) {
			return null;
		}
		// Straight from Google's token endpoint over TLS, so the claims can be read without re-checking the signature.
		JsonNode claims = json.readTree(new String(Base64.getUrlDecoder().decode(parts[1]), StandardCharsets.UTF_8));
		return text(claims, "email");
	}

	private static String text(JsonNode n, String field) {
		JsonNode v = n.get(field);
		return v == null || v.isNull() ? null : v.asString();
	}

	private static String form(Map<String, String> fields) {
		return fields.entrySet().stream()
			.map(e -> URLEncoder.encode(e.getKey(), StandardCharsets.UTF_8) + "="
					+ URLEncoder.encode(e.getValue() == null ? "" : e.getValue(), StandardCharsets.UTF_8))
			.collect(Collectors.joining("&"));
	}

}
