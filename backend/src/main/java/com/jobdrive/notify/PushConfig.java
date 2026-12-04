package com.jobdrive.notify;

import java.nio.file.Files;
import java.nio.file.Path;
import java.security.KeyFactory;
import java.security.interfaces.RSAPrivateKey;
import java.security.spec.PKCS8EncodedKeySpec;
import java.time.Clock;
import java.time.Instant;
import java.util.Base64;
import java.util.Date;
import java.util.List;
import java.util.Map;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.http.MediaType;
import org.springframework.util.LinkedMultiValueMap;
import org.springframework.web.client.RestClient;

import com.nimbusds.jose.JWSAlgorithm;
import com.nimbusds.jose.JWSHeader;
import com.nimbusds.jose.crypto.RSASSASigner;
import com.nimbusds.jwt.JWTClaimsSet;
import com.nimbusds.jwt.SignedJWT;

import tools.jackson.databind.JsonNode;
import tools.jackson.databind.json.JsonMapper;

/**
 * Push delivery (D-63). With {@code PUSH_SENDER=FCM} and a Firebase service-account file, pushes
 * go through the FCM HTTP v1 API; otherwise they are only logged. FCM is free; no Firebase SDK
 * is needed on the server: the OAuth token is signed with Nimbus, already on the classpath.
 */
@Configuration
class PushConfig {

	private static final Logger log = LoggerFactory.getLogger(PushConfig.class);

	@Bean
	PushSender pushSender(@Value("${jobdrive.push.sender:LOG}") String sender,
			@Value("${jobdrive.push.fcm-service-account-file:}") String file, JsonMapper json, Clock clock)
			throws Exception {
		if ("FCM".equalsIgnoreCase(sender) && !file.isBlank()) {
			JsonNode sa = json.readTree(Files.readString(Path.of(file)));
			log.info("Push: FCM HTTP v1 for project {}", sa.get("project_id").asString());
			return new FcmPushSender(sa, json, clock);
		}
		return (tokens, title, body, data) -> log.info("Push (log only) to {} device(s): {} - {}", tokens.size(), title,
				body);
	}

	static final class FcmPushSender implements PushSender {

		private final String projectId;
		private final String clientEmail;
		private final RSAPrivateKey key;
		private final JsonMapper json;
		private final Clock clock;
		private final RestClient http = RestClient.create();
		private String accessToken;
		private Instant tokenExpires = Instant.EPOCH;

		FcmPushSender(JsonNode sa, JsonMapper json, Clock clock) throws Exception {
			this.projectId = sa.get("project_id").asString();
			this.clientEmail = sa.get("client_email").asString();
			String pem = sa.get("private_key").asString()
				.replace("-----BEGIN PRIVATE KEY-----", "")
				.replace("-----END PRIVATE KEY-----", "")
				.replace("\n", "")
				.replace("\r", "")
				.strip();
			this.key = (RSAPrivateKey) KeyFactory.getInstance("RSA")
				.generatePrivate(new PKCS8EncodedKeySpec(Base64.getDecoder().decode(pem)));
			this.json = json;
			this.clock = clock;
		}

		private synchronized String token() throws Exception {
			Instant now = clock.instant();
			if (accessToken != null && now.isBefore(tokenExpires.minusSeconds(60))) {
				return accessToken;
			}
			SignedJWT jwt = new SignedJWT(new JWSHeader(JWSAlgorithm.RS256), new JWTClaimsSet.Builder()
				.issuer(clientEmail)
				.audience("https://oauth2.googleapis.com/token")
				.claim("scope", "https://www.googleapis.com/auth/firebase.messaging")
				.issueTime(Date.from(now))
				.expirationTime(Date.from(now.plusSeconds(3600)))
				.build());
			jwt.sign(new RSASSASigner(key));
			var form = new LinkedMultiValueMap<String, String>();
			form.add("grant_type", "urn:ietf:params:oauth:grant-type:jwt-bearer");
			form.add("assertion", jwt.serialize());
			JsonNode res = json.readTree(http.post()
				.uri("https://oauth2.googleapis.com/token")
				.contentType(MediaType.APPLICATION_FORM_URLENCODED)
				.body(form)
				.retrieve()
				.body(String.class));
			accessToken = res.get("access_token").asString();
			tokenExpires = now.plusSeconds(res.get("expires_in").asLong());
			return accessToken;
		}

		@Override
		public void send(List<String> tokens, String title, String body, Map<String, String> data) {
			for (String t : tokens) {
				try {
					String payload = json.writeValueAsString(Map.of("message",
							Map.of("token", t, "notification", Map.of("title", title, "body", body), "data", data)));
					http.post()
						.uri("https://fcm.googleapis.com/v1/projects/" + projectId + "/messages:send")
						.header("Authorization", "Bearer " + token())
						.contentType(MediaType.APPLICATION_JSON)
						.body(payload)
						.retrieve()
						.toBodilessEntity();
				}
				catch (Exception e) {
					log.warn("Push to one device failed: {}", e.getMessage());
				}
			}
		}

	}

}
