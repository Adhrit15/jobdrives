package com.jobdrive.drive;

import java.time.format.DateTimeFormatter;
import java.util.Comparator;
import java.util.List;
import java.util.Locale;
import java.util.UUID;

import org.springframework.http.CacheControl;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.util.HtmlUtils;

import com.jobdrive.common.ApiException;
import com.jobdrive.config.PlatformProperties;

import jakarta.servlet.http.HttpServletRequest;

/**
 * Drives anyone can see without signing in (D-78): the JSON the web app shows on a shared link,
 * and the short link /d/{id} itself. That link is a tiny HTML page carrying the drive's title and
 * date for WhatsApp, LinkedIn and other previews, then it opens the drive in the app.
 */
@RestController
class PublicDriveController {

	private static final DateTimeFormatter DAY = DateTimeFormatter.ofPattern("EEE d MMM yyyy", Locale.ENGLISH);
	private static final DateTimeFormatter TIME = DateTimeFormatter.ofPattern("h:mm a", Locale.ENGLISH);

	private final DriveStore drives;
	private final PlatformProperties platform;

	PublicDriveController(DriveStore drives, PlatformProperties platform) {
		this.drives = drives;
		this.platform = platform;
	}

	/**
	 * Open drives anyone can browse before signing in; enrolling needs an account. {@code q} matches the
	 * drive's title, company or a role; {@code city} is a city code. Soonest first.
	 */
	@GetMapping("/api/v1/public/drives")
	List<DriveView> open(@RequestParam(required = false) String q, @RequestParam(required = false) String city,
			@RequestParam(defaultValue = "DRIVE") SeekerDriveService.KindFilter kind) {
		String query = q == null ? "" : q.strip().toLowerCase(Locale.ROOT);
		return drives.views(drives.openIds())
			.stream()
			.filter(d -> query.isEmpty() || d.title().toLowerCase(Locale.ROOT).contains(query)
					|| d.companyName().toLowerCase(Locale.ROOT).contains(query)
					|| d.roles().stream().anyMatch(r -> r.name().toLowerCase(Locale.ROOT).contains(query)))
			.filter(kind::accepts)
			.filter(d -> SeekerDriveService.inCity(d, city))
			.sorted(Comparator.comparing(DriveView::startsAt))
			.toList();
	}

	/** Published drives only; a draft looks like it doesn't exist. */
	@GetMapping("/api/v1/public/drives/{id}")
	DriveView drive(@PathVariable UUID id) {
		return published(id);
	}

	@GetMapping(value = "/d/{id}", produces = MediaType.TEXT_HTML_VALUE)
	ResponseEntity<String> shareLink(@PathVariable String id, HttpServletRequest req) {
		DriveView d;
		try {
			d = published(UUID.fromString(id));
		}
		catch (IllegalArgumentException | ApiException e) {
			return ResponseEntity.status(HttpStatus.NOT_FOUND).contentType(MediaType.TEXT_HTML)
				.body(page("Drive not found · JobDrives", "This drive doesn't exist or was removed.", "/", base(req) + "/"));
		}
		String title = d.title() + " · " + d.companyName();
		String desc = d.isJob() ? jobLine(d) : "Walk-in drive on " + d.date().format(DAY) + " at " + d.startTime().format(TIME) + ", "
				+ d.venueName() + ", " + d.venueCityName() + ". " + d.roles().size()
				+ (d.roles().size() == 1 ? " role" : " roles") + ". Enroll free on JobDrives.";
		String app = "/#/drive/" + d.id();
		return ResponseEntity.ok()
			.contentType(MediaType.TEXT_HTML)
			.cacheControl(CacheControl.noCache())
			.body(page(title, desc, app, base(req) + "/d/" + d.id()));
	}

	private static String jobLine(DriveView d) {
		String type = switch (d.employmentType()) {
			case "PART_TIME" -> "Part-time job";
			case "INTERNSHIP" -> "Internship";
			case "CONTRACT" -> "Contract job";
			default -> "Full-time job";
		};
		String place = switch (d.workMode()) {
			case "REMOTE" -> "remote";
			case "HYBRID" -> "hybrid, " + d.venueCityName();
			default -> d.venueCityName();
		};
		return type + ", " + place + (d.salary().isEmpty() ? "" : ". " + d.salary()) + ". Apply by "
				+ d.date().format(DAY) + " on JobDrives.";
	}

	private DriveView published(UUID id) {
		return drives.view(id)
			.filter(v -> !"DRAFT".equals(v.status()) && drives.companyRecruiting(id))
			.orElseThrow(DriveService::notFound);
	}

	private String base(HttpServletRequest req) {
		String configured = platform.publicUrl();
		if (configured != null && !configured.isBlank()) {
			return configured.replaceAll("/+$", "");
		}
		String host = req.getScheme() + "://" + req.getServerName();
		int port = req.getServerPort();
		boolean defaultPort = ("https".equals(req.getScheme()) && port == 443) || ("http".equals(req.getScheme()) && port == 80);
		return defaultPort ? host : host + ":" + port;
	}

	private static String page(String title, String desc, String appPath, String canonical) {
		String t = HtmlUtils.htmlEscape(title);
		String d = HtmlUtils.htmlEscape(desc);
		String app = HtmlUtils.htmlEscape(appPath);
		return """
				<!DOCTYPE html>
				<html lang="en"><head><meta charset="utf-8">
				<meta name="viewport" content="width=device-width, initial-scale=1">
				<title>%1$s</title>
				<meta name="description" content="%2$s">
				<meta property="og:type" content="website">
				<meta property="og:site_name" content="JobDrives by BhaskyITSolutions">
				<meta property="og:title" content="%1$s">
				<meta property="og:description" content="%2$s">
				<meta property="og:url" content="%4$s">
				<meta name="twitter:card" content="summary">
				<meta name="twitter:title" content="%1$s">
				<meta name="twitter:description" content="%2$s">
				<meta http-equiv="refresh" content="0; url=%3$s">
				<style>body{font-family:system-ui,sans-serif;background:#14161A;color:#fff;display:grid;place-items:center;min-height:90vh;margin:0}
				a{color:#C6F432}</style>
				</head><body><main><h1 style="font-size:20px">%1$s</h1><p>%2$s</p>
				<p><a href="%3$s">Open in JobDrives</a></p>
				<p style="color:#9aa0a6;font-size:13px">Built by BhaskyITSolutions</p></main>
				<script>location.replace(%5$s)</script></body></html>
				""".formatted(t, d, app, HtmlUtils.htmlEscape(canonical), "\"" + appPath.replace("\"", "") + "\"");
	}

}
