package com.jobdrive.auth.otp;

import java.time.Instant;
import java.util.UUID;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.EnumType;
import jakarta.persistence.Enumerated;
import jakarta.persistence.Id;
import jakarta.persistence.Table;

@Entity
@Table(name = "otp_challenges")
public class OtpChallenge {

	@Id
	private UUID id;

	@Enumerated(EnumType.STRING)
	@Column(nullable = false)
	private Channel channel;

	@Column(nullable = false)
	private String destination;

	@Column(name = "code_hash", nullable = false)
	private String codeHash;

	@Column(nullable = false)
	private int attempts;

	@Column(name = "expires_at", nullable = false)
	private Instant expiresAt;

	@Column(name = "consumed_at")
	private Instant consumedAt;

	@Column(name = "created_at", nullable = false)
	private Instant createdAt;

	protected OtpChallenge() {
	}

	OtpChallenge(UUID id, Destination destination, String codeHash, Instant now, Instant expiresAt) {
		this.id = id;
		this.channel = destination.channel();
		this.destination = destination.value();
		this.codeHash = codeHash;
		this.createdAt = now;
		this.expiresAt = expiresAt;
	}

	boolean isUsable(Instant now, int maxAttempts) {
		return consumedAt == null && now.isBefore(expiresAt) && attempts < maxAttempts;
	}

	void recordAttempt() {
		attempts++;
	}

	void consume(Instant now) {
		consumedAt = now;
	}

	public UUID getId() {
		return id;
	}

	public Channel getChannel() {
		return channel;
	}

	public String getDestination() {
		return destination;
	}

	String getCodeHash() {
		return codeHash;
	}

	public int getAttempts() {
		return attempts;
	}

	public Instant getExpiresAt() {
		return expiresAt;
	}

}
