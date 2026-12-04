package com.jobdrive.cv;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.multipart;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import java.io.ByteArrayOutputStream;
import java.util.List;

import org.apache.pdfbox.pdmodel.PDDocument;
import org.apache.pdfbox.pdmodel.PDPage;
import org.apache.pdfbox.pdmodel.PDPageContentStream;
import org.apache.pdfbox.pdmodel.font.PDType1Font;
import org.apache.pdfbox.pdmodel.font.Standard14Fonts;
import java.util.zip.ZipEntry;
import java.util.zip.ZipOutputStream;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.mock.web.MockMultipartFile;
import org.springframework.test.web.servlet.ResultActions;

import com.jobdrive.support.Api;
import com.jobdrive.support.AuthTestConfig;
import com.jobdrive.support.IntegrationTest;
import com.jobdrive.taxonomy.SkillTagger;

public class CvIntegrationTest extends IntegrationTest {

	@Autowired
	AuthTestConfig.MemoryCvStorage storage;

	@Autowired
	SkillTagger tagger;

	Api api;
	String token;

	@BeforeEach
	void signIn() throws Exception {
		api = new Api(mvc);
		token = Api.read(seekerSession(randomMobile()), "$.accessToken");
	}

	public static byte[] pdf(String... lines) throws Exception {
		try (PDDocument doc = new PDDocument(); ByteArrayOutputStream out = new ByteArrayOutputStream()) {
			PDPage page = new PDPage();
			doc.addPage(page);
			try (PDPageContentStream cs = new PDPageContentStream(doc, page)) {
				cs.beginText();
				cs.setFont(new PDType1Font(Standard14Fonts.FontName.HELVETICA), 12);
				cs.newLineAtOffset(50, 700);
				for (String l : lines) {
					cs.showText(l);
					cs.newLineAtOffset(0, -16);
				}
				cs.endText();
			}
			doc.save(out);
			return out.toByteArray();
		}
	}

	static byte[] docx(String text) throws Exception {
		// Written by hand: the app only ships POI's lite schemas, which can read but not create.
		ByteArrayOutputStream out = new ByteArrayOutputStream();
		try (ZipOutputStream zip = new ZipOutputStream(out)) {
			entry(zip, "[Content_Types].xml", """
					<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
					<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
					<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
					<Default Extension="xml" ContentType="application/xml"/>
					<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>
					</Types>""");
			entry(zip, "_rels/.rels", """
					<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
					<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
					<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>
					</Relationships>""");
			entry(zip, "word/document.xml", """
					<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
					<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
					<w:body><w:p><w:r><w:t>%s</w:t></w:r></w:p></w:body></w:document>""".formatted(text));
		}
		return out.toByteArray();
	}

	static void entry(ZipOutputStream zip, String name, String xml) throws Exception {
		zip.putNextEntry(new ZipEntry(name));
		zip.write(xml.getBytes(java.nio.charset.StandardCharsets.UTF_8));
		zip.closeEntry();
	}

	ResultActions upload(String name, byte[] bytes, String claimedType, boolean consent) throws Exception {
		return mvc.perform(multipart("/api/v1/seeker/cv").file(new MockMultipartFile("file", name, claimedType, bytes))
				.param("consent", String.valueOf(consent)).header("Authorization", "Bearer " + token));
	}

	@Test
	void aPdfIsStoredPrivatelyAndTagged() throws Exception {
		upload("Ravi CV.pdf", pdf("Ravi Kumar - B.Tech CSE", "Skills: Core Java, Spring Boot, MySQL, React.js"),
				"application/pdf", true)
			.andExpect(status().isOk())
			.andExpect(jsonPath("$.fileName").value("Ravi CV.pdf"))
			.andExpect(jsonPath("$.mime").value("application/pdf"))
			.andExpect(jsonPath("$.textExtracted").value(true))
			.andExpect(jsonPath("$.tags[*].code").value(org.hamcrest.Matchers.hasItems("JAVA", "SPRING", "REACT")));

		assertThat(storage.files.keySet()).anyMatch(k -> k.startsWith("cvs/") && k.endsWith(".pdf"));
		api.get("/api/v1/seeker/cv/url", token)
			.andExpect(status().isOk())
			.andExpect(jsonPath("$.url").value(org.hamcrest.Matchers.startsWith("https://storage.test/cvs/")))
			.andExpect(jsonPath("$.expiresInSeconds").value(300));
	}

	@Test
	void aDocxIsAccepted() throws Exception {
		upload("cv.docx", docx("Experienced in Python and Django and AWS"),
				"application/vnd.openxmlformats-officedocument.wordprocessingml.document", true)
			.andExpect(status().isOk())
			.andExpect(jsonPath("$.tags[*].code").value(org.hamcrest.Matchers.hasItem("PYTHON")));
	}

	@Test
	void consentIsRequired() throws Exception {
		upload("cv.pdf", pdf("Java"), "application/pdf", false)
			.andExpect(status().isBadRequest())
			.andExpect(jsonPath("$.code").value("CONSENT_REQUIRED"));
	}

	@Test
	void aRenamedFileIsRejectedByItsContent() throws Exception {
		upload("cv.pdf", "MZ this is really an executable".getBytes(), "application/pdf", true)
			.andExpect(status().isUnsupportedMediaType())
			.andExpect(jsonPath("$.code").value("CV_TYPE_INVALID"));
	}

	@Test
	void filesOverFiveMegabytesAreRejected() throws Exception {
		byte[] big = new byte[5 * 1024 * 1024 + 1];
		upload("cv.pdf", big, "application/pdf", true)
			.andExpect(status().isPayloadTooLarge())
			.andExpect(jsonPath("$.code").value("CV_TOO_LARGE"));
	}

	@Test
	void uploadingAgainReplacesTheFile() throws Exception {
		upload("a.pdf", pdf("Java"), "application/pdf", true).andExpect(status().isOk());
		int before = storage.files.size();
		upload("b.pdf", pdf("Python"), "application/pdf", true).andExpect(status().isOk());
		assertThat(storage.files).hasSize(before);
		api.get("/api/v1/seeker/cv", token).andExpect(jsonPath("$.fileName").value("b.pdf"));
	}

	@Test
	void removedTagsStayRemovedAfterReupload() throws Exception {
		upload("a.pdf", pdf("Java and SQL"), "application/pdf", true).andExpect(status().isOk());
		api.put("/api/v1/seeker/skills", token, "{\"codes\":[\"SQL\",\"DOCKER\"]}")
			.andExpect(status().isOk())
			.andExpect(jsonPath("$[*].code").value(org.hamcrest.Matchers.containsInAnyOrder("SQL", "DOCKER")));
		upload("a.pdf", pdf("Java and SQL"), "application/pdf", true).andExpect(status().isOk());
		api.get("/api/v1/seeker/skills", token)
			.andExpect(jsonPath("$[*].code").value(org.hamcrest.Matchers.not(org.hamcrest.Matchers.hasItem("JAVA"))));
	}

	@Test
	void deletingTheCvRemovesTheFile() throws Exception {
		upload("a.pdf", pdf("Java"), "application/pdf", true).andExpect(status().isOk());
		api.delete("/api/v1/seeker/cv", token).andExpect(status().isNoContent());
		api.get("/api/v1/seeker/cv", token).andExpect(status().isNotFound());
	}

	@Test
	void anonymousCallersAreRefused() throws Exception {
		api.get("/api/v1/seeker/cv/url", null).andExpect(status().isUnauthorized());
	}

	@Nested
	class Tagger {

		@Test
		void wholeWordsOnly() {
			assertThat(tagger.tag("Worked with JavaScript and TypeScript")).doesNotContain("JAVA")
				.contains("JAVASCRIPT", "TYPESCRIPT");
			assertThat(tagger.tag("Core Java.")).contains("JAVA");
		}

		@Test
		void symbolsAndPhrases() {
			assertThat(tagger.tag("C++, C# and spring\nboot")).contains("CPP", "CSHARP", "SPRING");
			assertThat(tagger.tag("I like to go to the spring fair")).doesNotContain("GO", "SPRING");
		}

		@Test
		void emptyText() {
			assertThat(tagger.tag(null)).isEmpty();
			assertThat(tagger.tag(" ")).isEqualTo(java.util.Set.of());
			assertThat(List.copyOf(tagger.tag("java python"))).containsExactly("JAVA", "PYTHON");
		}

	}

}
