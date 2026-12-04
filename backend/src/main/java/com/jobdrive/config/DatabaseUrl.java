package com.jobdrive.config;

import java.net.URI;
import java.util.Arrays;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.stream.Collectors;

/**
 * Hosted PostgreSQL providers (Neon, Render, Supabase) hand out one connection string such as
 * {@code postgresql://user:pass@host/db?sslmode=require}. Spring wants a JDBC URL plus a separate
 * user and password, so {@code DATABASE_URL} is split here, before Spring starts (D-69).
 * Without {@code DATABASE_URL} nothing changes and DB_URL / DB_USER / DB_PASSWORD are used.
 */
public final class DatabaseUrl {

	private DatabaseUrl() {
	}

	/** The Spring properties for a {@code postgres://} or {@code postgresql://} URL. */
	public static Map<String, String> toSpringProperties(String databaseUrl) {
		URI uri = URI.create(databaseUrl.strip());
		if (!"postgres".equals(uri.getScheme()) && !"postgresql".equals(uri.getScheme())) {
			throw new IllegalArgumentException("DATABASE_URL must start with postgres:// or postgresql://");
		}
		String host = uri.getHost();
		// Neon's pooled endpoint runs PgBouncer in transaction mode, which Flyway's migration lock
		// doesn't work with. The direct endpoint is the same name without "-pooler".
		if (host.contains("-pooler.")) {
			host = host.replace("-pooler.", ".");
		}
		int port = uri.getPort() == -1 ? 5432 : uri.getPort();
		String query = uri.getRawQuery() == null ? ""
				: Arrays.stream(uri.getRawQuery().split("&"))
					// libpq option the JDBC driver doesn't understand; TLS is still required by sslmode.
					.filter(p -> !p.startsWith("channel_binding="))
					.collect(Collectors.joining("&"));
		var props = new LinkedHashMap<String, String>();
		props.put("spring.datasource.url",
				"jdbc:postgresql://" + host + ":" + port + uri.getRawPath() + (query.isEmpty() ? "" : "?" + query));
		String userInfo = uri.getUserInfo(); // percent-decoded; a user name can't contain ':'
		if (userInfo != null) {
			int colon = userInfo.indexOf(':');
			props.put("spring.datasource.username", colon < 0 ? userInfo : userInfo.substring(0, colon));
			if (colon >= 0) {
				props.put("spring.datasource.password", userInfo.substring(colon + 1));
			}
		}
		return props;
	}

	/** Called from {@code main}: applies {@code DATABASE_URL} as system properties, which win over application.yml. */
	public static void apply() {
		String url = System.getenv("DATABASE_URL");
		if (url != null && !url.isBlank()) {
			toSpringProperties(url).forEach(System::setProperty);
		}
	}

}
