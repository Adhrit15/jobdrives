package com.jobdrive.live;

import static com.jobdrive.support.Fixtures.json;
import static org.assertj.core.api.Assertions.assertThat;

import java.lang.reflect.Type;
import java.util.Map;
import java.util.concurrent.BlockingQueue;
import java.util.concurrent.LinkedBlockingQueue;
import java.util.concurrent.TimeUnit;

import org.junit.jupiter.api.Test;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.web.server.LocalServerPort;
import org.springframework.messaging.converter.JacksonJsonMessageConverter;
import org.springframework.messaging.simp.stomp.StompFrameHandler;
import org.springframework.messaging.simp.stomp.StompHeaders;
import org.springframework.messaging.simp.stomp.StompSession;
import org.springframework.messaging.simp.stomp.StompSessionHandlerAdapter;
import org.springframework.web.socket.WebSocketHttpHeaders;
import org.springframework.web.socket.client.standard.StandardWebSocketClient;
import org.springframework.web.socket.messaging.WebSocketStompClient;

import com.jobdrive.support.Api;
import com.jobdrive.support.Fixtures;
import com.jobdrive.support.IntegrationTest;

/** Acceptance criterion 4: a recruiter sees a new enrollment within 2 seconds, without refreshing. */
@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT)
class LiveViewTest extends IntegrationTest {

	@LocalServerPort
	int port;

	StompSession connect(String token) throws Exception {
		WebSocketStompClient client = new WebSocketStompClient(new StandardWebSocketClient());
		client.setMessageConverter(new JacksonJsonMessageConverter());
		StompHeaders headers = new StompHeaders();
		headers.add("Authorization", "Bearer " + token);
		return client.connectAsync("ws://localhost:" + port + "/ws", new WebSocketHttpHeaders(), headers,
				new StompSessionHandlerAdapter() {
				}).get(5, TimeUnit.SECONDS);
	}

	BlockingQueue<Map<String, Object>> subscribe(StompSession session, String driveId) {
		BlockingQueue<Map<String, Object>> queue = new LinkedBlockingQueue<>();
		session.subscribe("/topic/drives/" + driveId + "/enrollments", new StompFrameHandler() {
			@Override
			public Type getPayloadType(StompHeaders headers) {
				return Map.class;
			}

			@Override
			@SuppressWarnings("unchecked")
			public void handleFrame(StompHeaders headers, Object payload) {
				queue.add((Map<String, Object>) payload);
			}
		});
		return queue;
	}

	@Test
	@SuppressWarnings("unchecked")
	void aNewEnrollmentReachesTheRecruiterWithinTwoSeconds() throws Exception {
		Fixtures fx = new Fixtures(this);
		Api api = new Api(mvc);
		String recruiter = fx.recruiter();
		String drive = fx.openDrive(recruiter);
		String driveId = Api.read(drive, "$.id");
		String roleId = Api.read(drive, "$.roles[0].id");
		String seeker = fx.seekerWithCv();

		BlockingQueue<Map<String, Object>> live = subscribe(connect(recruiter), driveId);
		// A seeker may not listen in: the server refuses the subscription and closes the session.
		BlockingQueue<Map<String, Object>> snoop = subscribe(connect(seeker), driveId);
		Thread.sleep(300); // let the SUBSCRIBE frames reach the broker

		long start = System.nanoTime();
		api.post("/api/v1/seeker/drives/" + driveId + "/enroll", seeker, json(Map.of("roleId", roleId)));
		Map<String, Object> update = live.poll(2, TimeUnit.SECONDS);
		long millis = (System.nanoTime() - start) / 1_000_000;

		assertThat(update).as("live update within 2 s").isNotNull();
		assertThat(millis).isLessThan(2000);
		assertThat(update).containsEntry("type", "ENROLLMENT").containsEntry("slotsLeft", 99);
		Map<String, Object> enrollee = (Map<String, Object>) update.get("enrollee");
		assertThat(enrollee).containsEntry("status", "CONFIRMED");
		assertThat((Map<String, Object>) enrollee.get("seeker")).containsEntry("name", "Ravi Kumar");
		assertThat(snoop.poll(300, TimeUnit.MILLISECONDS)).isNull();
	}

}
