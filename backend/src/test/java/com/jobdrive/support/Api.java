package com.jobdrive.support;

import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.ResultActions;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;
import org.springframework.test.web.servlet.request.MockMvcRequestBuilders;

import com.jayway.jsonpath.JsonPath;

/** Small JSON-over-MockMvc helper so tests read like API calls. A null token sends none. */
public record Api(MockMvc mvc) {

	public ResultActions post(String url, String token, String json) throws Exception {
		return send(MockMvcRequestBuilders.post(url), token, json);
	}

	public ResultActions patch(String url, String token, String json) throws Exception {
		return send(MockMvcRequestBuilders.patch(url), token, json);
	}

	public ResultActions put(String url, String token, String json) throws Exception {
		return send(MockMvcRequestBuilders.put(url), token, json);
	}

	public ResultActions delete(String url, String token) throws Exception {
		return send(MockMvcRequestBuilders.delete(url), token, null);
	}

	public ResultActions get(String url, String token) throws Exception {
		return send(MockMvcRequestBuilders.get(url), token, null);
	}

	/** Staff login; returns the session JSON (any status). */
	public String login(String email, String password) throws Exception {
		return body(post("/api/v1/auth/login", null, "{\"email\":\"%s\",\"password\":\"%s\"}".formatted(email, password)));
	}

	public static String body(ResultActions r) throws Exception {
		return r.andReturn().getResponse().getContentAsString();
	}

	public static <T> T read(String json, String path) {
		return JsonPath.read(json, path);
	}

	private ResultActions send(MockHttpServletRequestBuilder req, String token, String json) throws Exception {
		if (token != null) {
			req.header("Authorization", "Bearer " + token);
		}
		if (json != null) {
			req.contentType(MediaType.APPLICATION_JSON).content(json);
		}
		return mvc.perform(req);
	}

}
