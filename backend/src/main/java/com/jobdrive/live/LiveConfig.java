package com.jobdrive.live;

import java.util.Set;
import java.util.UUID;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

import org.springframework.context.annotation.Configuration;
import org.springframework.messaging.Message;
import org.springframework.messaging.MessageChannel;
import org.springframework.messaging.MessageDeliveryException;
import org.springframework.messaging.simp.config.ChannelRegistration;
import org.springframework.messaging.simp.config.MessageBrokerRegistry;
import org.springframework.messaging.simp.stomp.StompCommand;
import org.springframework.messaging.simp.stomp.StompHeaderAccessor;
import org.springframework.messaging.support.ChannelInterceptor;
import org.springframework.messaging.support.MessageHeaderAccessor;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.security.oauth2.jwt.JwtDecoder;
import org.springframework.security.oauth2.server.resource.authentication.JwtAuthenticationToken;
import org.springframework.web.socket.config.annotation.EnableWebSocketMessageBroker;
import org.springframework.web.socket.config.annotation.StompEndpointRegistry;
import org.springframework.web.socket.config.annotation.WebSocketMessageBrokerConfigurer;

import com.jobdrive.config.SecurityConfig;
import com.jobdrive.config.SecurityProperties;
import com.jobdrive.drive.DriveService;

/**
 * STOMP over WebSocket for the recruiter live view (brief, feature 9). The client sends its
 * access token in the CONNECT frame; a recruiter may subscribe only to drives of their own
 * company. In-memory broker for one instance (D-23).
 */
@Configuration
@EnableWebSocketMessageBroker
class LiveConfig implements WebSocketMessageBrokerConfigurer {

	static final Pattern DRIVE_TOPIC = Pattern.compile("/topic/drives/([0-9a-f-]{36})/enrollments");

	private final JwtDecoder jwt;
	private final DriveService drives;
	private final SecurityProperties props;

	LiveConfig(JwtDecoder jwt, DriveService drives, SecurityProperties props) {
		this.jwt = jwt;
		this.drives = drives;
		this.props = props;
	}

	@Override
	public void registerStompEndpoints(StompEndpointRegistry registry) {
		registry.addEndpoint("/ws").setAllowedOriginPatterns(props.corsAllowedOriginPatterns().toArray(String[]::new));
	}

	@Override
	public void configureMessageBroker(MessageBrokerRegistry registry) {
		registry.enableSimpleBroker("/topic").setHeartbeatValue(new long[] { 10_000, 10_000 })
			.setTaskScheduler(heartbeatScheduler());
		registry.setApplicationDestinationPrefixes("/app");
	}

	private static org.springframework.scheduling.concurrent.ThreadPoolTaskScheduler heartbeatScheduler() {
		var s = new org.springframework.scheduling.concurrent.ThreadPoolTaskScheduler();
		s.setPoolSize(1);
		s.setThreadNamePrefix("ws-heartbeat-");
		s.initialize();
		return s;
	}

	@Override
	public void configureClientInboundChannel(ChannelRegistration registration) {
		registration.interceptors(new ChannelInterceptor() {
			@Override
			public Message<?> preSend(Message<?> message, MessageChannel channel) {
				StompHeaderAccessor acc = MessageHeaderAccessor.getAccessor(message, StompHeaderAccessor.class);
				if (acc == null || acc.getCommand() == null) {
					return message;
				}
				if (acc.getCommand() == StompCommand.CONNECT) {
					String header = acc.getFirstNativeHeader("Authorization");
					if (header == null || !header.startsWith("Bearer ")) {
						throw new MessageDeliveryException("Missing access token");
					}
					Jwt token = jwt.decode(header.substring(7));
					if (Boolean.TRUE.equals(token.getClaimAsBoolean(SecurityConfig.PASSWORD_CHANGE_CLAIM))) {
						throw new MessageDeliveryException("Password change required");
					}
					acc.setUser(new JwtAuthenticationToken(token));
				}
				else if (acc.getCommand() == StompCommand.SUBSCRIBE) {
					if (!(acc.getUser() instanceof JwtAuthenticationToken auth)) {
						throw new MessageDeliveryException("Not signed in");
					}
					Matcher m = DRIVE_TOPIC.matcher(String.valueOf(acc.getDestination()));
					String role = String.valueOf(auth.getToken().getClaimAsString(SecurityConfig.ROLE_CLAIM));
					// The platform admin recruits too, for a company they are a member of (as in the REST API).
					if (!m.matches() || !Set.of("RECRUITER", "ADMIN").contains(role)) {
						throw new MessageDeliveryException("Not allowed");
					}
					// Throws (404) unless the drive belongs to their company.
					drives.owned(UUID.fromString(auth.getToken().getSubject()), UUID.fromString(m.group(1)), false);
				}
				else if (acc.getCommand() == StompCommand.SEND) {
					throw new MessageDeliveryException("Read-only");
				}
				return message;
			}
		});
	}

}
