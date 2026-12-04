package com.jobdrive.auth.otp;

import static org.assertj.core.api.Assertions.assertThat;

import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;

import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;

import com.jobdrive.common.ApiException;
import com.jobdrive.support.IntegrationTest;

/** The row lock on the challenge means one code can only ever be redeemed once. */
class OtpConcurrencyTest extends IntegrationTest {

	@Autowired
	OtpService otp;

	@Test
	void parallelVerifiesOfOneCodeSucceedExactlyOnce() throws Exception {
		Destination d = Destination.parse(randomMobile()).orElseThrow();
		OtpService.Issued issued = otp.issue(d);

		int threads = 10;
		CountDownLatch start = new CountDownLatch(1);
		List<Future<Boolean>> results = new ArrayList<>();
		try (ExecutorService pool = Executors.newFixedThreadPool(threads)) {
			for (int i = 0; i < threads; i++) {
				results.add(pool.submit(() -> {
					start.await();
					try {
						otp.verify(issued.challenge().getId(), issued.code());
						return true;
					}
					catch (ApiException e) {
						return false;
					}
				}));
			}
			start.countDown();
			int successes = 0;
			for (Future<Boolean> f : results) {
				successes += f.get() ? 1 : 0;
			}
			assertThat(successes).isEqualTo(1);
		}
	}

}
