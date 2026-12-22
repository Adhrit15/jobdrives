package com.jobdrive.cv;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import java.net.URI;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.util.UUID;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.mock.web.MockHttpServletRequest;
import org.springframework.test.context.TestPropertySource;
import org.springframework.test.web.servlet.request.MockMvcRequestBuilders;
import org.springframework.transaction.support.TransactionSynchronization;
import org.springframework.transaction.support.TransactionSynchronizationManager;
import org.springframework.transaction.support.TransactionTemplate;
import org.springframework.web.context.request.RequestContextHolder;
import org.springframework.web.context.request.ServletRequestAttributes;

import com.jobdrive.auth.ExpiredRecordsCleanup;
import com.jobdrive.common.ApiException;
import com.jobdrive.gdrive.CvDriveStorage;
import com.jobdrive.support.Api;
import com.jobdrive.support.AuthTestConfig.FakeGoogleDrive;
import com.jobdrive.support.Fixtures;
import com.jobdrive.support.IntegrationTest;

/** CV files in the site's own Google Drive (D-82), and the clean-up of old sign-in records (D-83). */
@TestPropertySource(properties = { "jobdrive.storage.type=DATABASE", "jobdrive.cv-move-delay=1h" })
class CvDriveStorageIntegrationTest extends IntegrationTest {

	@Autowired
	DbCvStorage storage;

	@Autowired
	CvDriveStorage drive;

	@Autowired
	FakeGoogleDrive google;

	@Autowired
	JdbcClient jdbc;

	@Autowired
	TransactionTemplate tx;

	@Autowired
	ExpiredRecordsCleanup cleanup;

	Api api;
	Fixtures fx;

	@BeforeEach
	void setUp() throws Exception {
		api = new Api(mvc);
		fx = new Fixtures(this);
		for (String t : new String[] { "cv_blobs", "cv_drive_trash", "cv_drive_connection" }) {
			jdbc.sql("delete from " + t).update();
		}
		google.stored.clear();
		google.revoked.clear();
		google.failAuth = false;
		google.corruptDownloads = false;
		google.email = "storage@site.test";
	}

	String connect(String admin) throws Exception {
		String url = Api.read(Api.body(api.post("/api/v1/admin/cv-storage/connect", admin, null)
			.andExpect(status().isOk())), "$.url");
		String state = url.replaceAll(".*state=([^&]+).*", "$1");
		return api.get("/api/v1/integrations/google-drive/callback?code=" + UUID.randomUUID() + "&state=" + state, null)
			.andExpect(status().isFound()).andReturn().getResponse().getHeader("Location");
	}

	String save(String text) {
		String key = "cvs/" + UUID.randomUUID() + "/" + UUID.randomUUID() + ".pdf";
		storage.put(key, text.getBytes(StandardCharsets.UTF_8), "application/pdf");
		return key;
	}

	boolean inDatabase(String key) {
		return jdbc.sql("select bytes is not null from cv_blobs where storage_key = :k").param("k", key)
			.query(Boolean.class).single();
	}

	@Test
	void cvsMoveToDriveStayReadableAndAreDeletedThereToo() throws Exception {
		String admin = fx.admin();
		String early = save("uploaded before connecting");
		drive.moveDue();
		assertThat(inDatabase(early)).isTrue();

		assertThat(connect(admin)).endsWith("/#/admin?storage=connected");
		String later = save("uploaded after");
		drive.moveDue();
		assertThat(inDatabase(early)).isFalse();
		assertThat(inDatabase(later)).isFalse();
		assertThat(storage.get(early)).asString().isEqualTo("uploaded before connecting");
		api.get("/api/v1/admin/cv-storage", admin)
			.andExpect(jsonPath("$.account").value("storage@site.test"))
			.andExpect(jsonPath("$.inDrive").value(2))
			.andExpect(jsonPath("$.waiting").value(0))
			.andExpect(jsonPath("$.databaseBytes").isNumber());

		// The recruiter's signed link serves the file from Drive.
		RequestContextHolder.setRequestAttributes(new ServletRequestAttributes(new MockHttpServletRequest()));
		URI link = storage.signedUrl(later, "cv.pdf", Duration.ofMinutes(5));
		RequestContextHolder.resetRequestAttributes();
		assertThat(mvc.perform(MockMvcRequestBuilders.get(link)).andExpect(status().isOk()).andReturn().getResponse()
			.getContentAsString()).isEqualTo("uploaded after");

		// Deleting works from an after-commit hook, which is how CvService calls it.
		tx.executeWithoutResult(s -> TransactionSynchronizationManager
			.registerSynchronization(new TransactionSynchronization() {
				@Override
				public void afterCommit() {
					storage.delete(early);
				}
			}));
		assertThat(jdbc.sql("select count(*) from cv_blobs where storage_key = :k").param("k", early)
			.query(Integer.class).single()).isZero();
		assertThat(google.stored).hasSize(2);
		drive.moveDue();
		assertThat(google.stored).hasSize(1);
		assertThat(jdbc.sql("select count(*) from cv_drive_trash").query(Integer.class).single()).isZero();
	}

	@Test
	void theDatabaseCopyStaysUntilTheDriveCopyIsVerified() throws Exception {
		String admin = fx.admin();
		connect(admin);
		String key = save("precious");
		google.corruptDownloads = true;
		drive.moveDue();
		assertThat(inDatabase(key)).isTrue();
		assertThat(drive.status().lastError()).contains("didn't match");

		google.corruptDownloads = false;
		clock.advance(Duration.ofMinutes(5));
		drive.moveDue();
		assertThat(inDatabase(key)).isFalse();
		assertThat(drive.status().lastError()).isNull();
		drive.moveDue();
		assertThat(google.stored).hasSize(1);
	}

	@Test
	void lostAccessIsReportedAndOnlyTheSameAccountCanReconnect() throws Exception {
		String admin = fx.admin();
		connect(admin);
		String key = save("in drive");
		drive.moveDue();
		google.failAuth = true;
		clock.advance(Duration.ofHours(2));
		assertThatThrownBy(() -> storage.get(key)).isInstanceOfSatisfying(ApiException.class,
				e -> assertThat(e.getCode()).isEqualTo("CV_TEMPORARILY_UNAVAILABLE"));
		assertThat(drive.status().lastError()).contains("Connect the same account again");

		google.failAuth = false;
		clock.reset();
		google.email = "someone-else@site.test";
		assertThat(connect(admin)).endsWith("storage=wrong-account");
		google.email = "storage@site.test";
		assertThat(connect(admin)).endsWith("storage=connected");
		assertThat(storage.get(key)).asString().isEqualTo("in drive");
	}

	@Test
	void disconnectingACompanyOnTheSameAccountKeepsCvStorageWorking() throws Exception {
		String admin = fx.admin();
		connect(admin);
		String url = Api.read(Api.body(api.post("/api/v1/company/google-drive/connect", admin, null)), "$.url");
		api.get("/api/v1/integrations/google-drive/callback?code=c1&state=" + url.replaceAll(".*state=([^&]+).*", "$1"), null)
			.andExpect(status().isFound());
		api.post("/api/v1/company/google-drive/disconnect", admin, null).andExpect(status().isOk());
		assertThat(google.revoked).isEmpty();
	}

	@Test
	void onlyThePlatformAdminManagesCvStorage() throws Exception {
		String recruiter = fx.recruiter();
		api.get("/api/v1/admin/cv-storage", recruiter).andExpect(status().isForbidden());
		api.post("/api/v1/admin/cv-storage/connect", recruiter, null).andExpect(status().isForbidden());
	}

	@Test
	void oldSignInRecordsAreClearedAWeekAfterTheyExpire() throws Exception {
		seekerSession(randomMobile());
		String fresh = "select count(*) from refresh_tokens where expires_at > now()";
		int before = jdbc.sql(fresh).query(Integer.class).single();
		UUID user = jdbc.sql("select user_id from refresh_tokens limit 1").query(UUID.class).single();
		for (int days : new int[] { 3, 8 }) {
			jdbc.sql("""
					insert into refresh_tokens (id, user_id, family_id, token_hash, created_at, expires_at)
					values (gen_random_uuid(), :u, gen_random_uuid(), :h, now() - interval '60 days', now() - make_interval(days => :d))
					""").param("u", user).param("h", "old-" + days).param("d", days).update();
		}
		assertThat(cleanup.run()).isEqualTo(1);
		assertThat(jdbc.sql(fresh).query(Integer.class).single()).isEqualTo(before);
		assertThat(jdbc.sql("select count(*) from refresh_tokens where token_hash = 'old-3'").query(Integer.class).single())
			.isEqualTo(1);
	}

}
