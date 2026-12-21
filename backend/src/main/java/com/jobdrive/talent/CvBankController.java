package com.jobdrive.talent;

import java.util.UUID;

import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

/** Keyword search over the company's CV bank (D-75). CVs open through the usual signed, audited link. */
@RestController
class CvBankController {

	private final CvBankService bank;

	CvBankController(CvBankService bank) {
		this.bank = bank;
	}

	@GetMapping("/api/v1/recruiter/cv-bank")
	CvBankService.Page search(@AuthenticationPrincipal Jwt jwt, @RequestParam(required = false) String q,
			@RequestParam(defaultValue = "false") boolean selectedOnly, @RequestParam(defaultValue = "50") int limit) {
		return bank.search(UUID.fromString(jwt.getSubject()), q, selectedOnly, limit);
	}

}
