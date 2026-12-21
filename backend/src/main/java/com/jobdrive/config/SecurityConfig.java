package com.jobdrive.config;

import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.util.List;

import javax.crypto.SecretKey;
import javax.crypto.spec.SecretKeySpec;

import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.http.HttpMethod;
import org.springframework.security.config.Customizer;
import org.springframework.security.config.annotation.method.configuration.EnableMethodSecurity;
import org.springframework.security.config.annotation.web.builders.HttpSecurity;
import org.springframework.security.config.http.SessionCreationPolicy;
import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.security.oauth2.jose.jws.MacAlgorithm;
import org.springframework.security.oauth2.jwt.JwtDecoder;
import org.springframework.security.oauth2.jwt.JwtEncoder;
import org.springframework.security.oauth2.jwt.JwtValidators;
import org.springframework.security.oauth2.jwt.NimbusJwtDecoder;
import org.springframework.security.oauth2.jwt.NimbusJwtEncoder;
import org.springframework.security.oauth2.server.resource.authentication.JwtAuthenticationConverter;
import org.springframework.security.oauth2.server.resource.authentication.JwtGrantedAuthoritiesConverter;
import org.springframework.security.oauth2.server.resource.web.authentication.BearerTokenAuthenticationFilter;
import org.springframework.security.web.SecurityFilterChain;
import org.springframework.web.cors.CorsConfiguration;
import org.springframework.web.cors.CorsConfigurationSource;
import org.springframework.web.cors.UrlBasedCorsConfigurationSource;

import com.jobdrive.common.RequestIdFilter;
import com.nimbusds.jose.jwk.source.ImmutableSecret;

/**
 * Stateless JWT security (D-19). Roles travel in the {@code role} claim and become
 * {@code ROLE_SEEKER}, {@code ROLE_RECRUITER} or {@code ROLE_ADMIN} authorities.
 */
@Configuration
@EnableMethodSecurity
public class SecurityConfig {

	public static final String ISSUER = "jobdrive";
	public static final String ROLE_CLAIM = "role";
	/** Present (true) while the user still has an admin-issued temporary password. */
	public static final String PASSWORD_CHANGE_CLAIM = "pwd_change";

	@Bean
	SecurityFilterChain securityFilterChain(HttpSecurity http) throws Exception {
		http
			.csrf(csrf -> csrf.disable()) // bearer tokens only, no cookies
			.cors(Customizer.withDefaults())
			.sessionManagement(s -> s.sessionCreationPolicy(SessionCreationPolicy.STATELESS))
			.authorizeHttpRequests(auth -> auth
				.requestMatchers("/actuator/health", "/actuator/health/**", "/error").permitAll()
				.requestMatchers(HttpMethod.POST, "/api/v1/auth/**").permitAll()
				// The WebSocket handshake carries no header; STOMP CONNECT is authenticated instead (LiveConfig).
				.requestMatchers("/ws", "/ws/**").permitAll()
				.requestMatchers(HttpMethod.GET, "/api/v1/public/**").permitAll()
				// Google sends the Drive consent back here; the signed state names the company (D-76).
				.requestMatchers(HttpMethod.GET, "/api/v1/integrations/google-drive/callback").permitAll()
				.requestMatchers("/api/v1/admin/**").hasRole("ADMIN")
				// The platform admin may also run drives for their own company (D-72).
				.requestMatchers("/api/v1/recruiter/**", "/api/v1/company/**").hasAnyRole("RECRUITER", "ADMIN")
				.requestMatchers("/api/v1/seeker/**").hasRole("SEEKER")
				// CVs kept in the database (D-68): the link itself is signed and expires.
				.requestMatchers(HttpMethod.GET, "/api/v1/files/cv").permitAll()
				// The Flutter web app, when this server also hosts it (D-68). Everything else needs a token.
				.requestMatchers(SecurityConfig::isWebAppFile).permitAll()
				.anyRequest().authenticated())
			.oauth2ResourceServer(rs -> rs.jwt(jwt -> jwt.jwtAuthenticationConverter(jwtAuthenticationConverter())))
			.addFilterAfter(new PasswordChangeRequiredFilter(), BearerTokenAuthenticationFilter.class);
		return http.build();
	}

	private static boolean isWebAppFile(jakarta.servlet.http.HttpServletRequest req) {
		String path = req.getRequestURI().substring(req.getContextPath().length());
		return HttpMethod.GET.matches(req.getMethod()) && !path.startsWith("/api/") && !path.startsWith("/actuator");
	}

	private static JwtAuthenticationConverter jwtAuthenticationConverter() {
		var authorities = new JwtGrantedAuthoritiesConverter();
		authorities.setAuthoritiesClaimName(ROLE_CLAIM);
		authorities.setAuthorityPrefix("ROLE_");
		var converter = new JwtAuthenticationConverter();
		converter.setJwtGrantedAuthoritiesConverter(authorities);
		return converter;
	}

	@Bean
	JwtDecoder jwtDecoder(SecurityProperties props) {
		NimbusJwtDecoder decoder = NimbusJwtDecoder.withSecretKey(signingKey(props))
			.macAlgorithm(MacAlgorithm.HS256)
			.build();
		decoder.setJwtValidator(JwtValidators.createDefaultWithIssuer(ISSUER));
		return decoder;
	}

	@Bean
	JwtEncoder jwtEncoder(SecurityProperties props) {
		return new NimbusJwtEncoder(new ImmutableSecret<>(signingKey(props)));
	}

	private static SecretKey signingKey(SecurityProperties props) {
		return new SecretKeySpec(props.jwtSecret().getBytes(StandardCharsets.UTF_8), "HmacSHA256");
	}

	@Bean
	PasswordEncoder passwordEncoder() {
		return new BCryptPasswordEncoder(12);
	}

	/** Lets the Flutter web app (recruiters, admins) call the API from its own origin. */
	@Bean
	CorsConfigurationSource corsConfigurationSource(SecurityProperties props) {
		var cors = new CorsConfiguration();
		cors.setAllowedOriginPatterns(props.corsAllowedOriginPatterns());
		cors.setAllowedMethods(List.of("GET", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"));
		cors.setAllowedHeaders(List.of("Authorization", "Content-Type", "Accept", RequestIdFilter.HEADER));
		cors.setExposedHeaders(List.of("Retry-After", RequestIdFilter.HEADER));
		cors.setAllowCredentials(false);
		cors.setMaxAge(Duration.ofHours(1));
		var source = new UrlBasedCorsConfigurationSource();
		source.registerCorsConfiguration("/**", cors);
		return source;
	}

}
