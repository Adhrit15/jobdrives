package com.jobdrive.notify;

import java.util.List;
import java.util.Map;

/** Sends a push to devices. Failures are logged, never thrown: the in-app notice is the record. */
public interface PushSender {

	void send(List<String> tokens, String title, String body, Map<String, String> data);

}
