package com.jobdrive.seeker;

import java.time.Clock;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.Optional;
import java.util.UUID;
import java.util.regex.Pattern;

import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import com.jobdrive.common.ApiException;
import com.jobdrive.common.FieldErrorsException;
import com.jobdrive.seeker.ReferenceData.Kind;
import com.jobdrive.seeker.SeekerProfile.ProfileValues;
import com.jobdrive.user.UserService;

/**
 * Reads and saves seeker profiles. Profile edits are not audited (D-44): they hold personal
 * data that "delete my account" must be able to erase, and the audit log is append-only.
 */
@Service
public class SeekerProfileService {

	private static final Pattern HAS_LETTER = Pattern.compile("\\p{L}");
	private static final Pattern SPACES = Pattern.compile("\\s+");

	private final SeekerProfileRepository profiles;
	private final ReferenceData reference;
	private final UserService users;
	private final Clock clock;

	SeekerProfileService(SeekerProfileRepository profiles, ReferenceData reference, UserService users, Clock clock) {
		this.profiles = profiles;
		this.reference = reference;
		this.users = users;
		this.clock = clock;
	}

	@Transactional(readOnly = true)
	public ProfileResponse get(UUID userId) {
		return profiles.findById(userId).map(this::toResponse).orElseThrow(SeekerProfileService::notFound);
	}

	@Transactional(readOnly = true)
	public Optional<String> fullName(UUID userId) {
		return profiles.findFullName(userId);
	}

	/** Creates the profile on first save (onboarding) and replaces it afterwards. */
	@Transactional
	public ProfileResponse save(UUID userId, ProfileRequest req) {
		// An access token outlives a deleted account by up to 15 minutes: don't recreate data.
		users.getActive(userId);
		ProfileValues values = validate(req);
		SeekerProfile profile = profiles.findById(userId)
			.orElseGet(() -> new SeekerProfile(userId, clock.instant()));
		profile.update(values, clock.instant());
		return toResponse(profiles.save(profile));
	}

	@Transactional
	public void delete(UUID userId) {
		profiles.deleteById(userId);
	}

	private ProfileValues validate(ProfileRequest req) {
		Map<String, String> errors = new LinkedHashMap<>();

		String name = tidy(req.fullName());
		if (name == null || !HAS_LETTER.matcher(name).find()) {
			errors.put("fullName", "Enter your name using letters");
		}

		String degreeOther = checkCode(Kind.DEGREE, "degree", req.degreeCode(), req.degreeOther(), errors);
		String branchOther = checkCode(Kind.BRANCH, "branch", req.branchCode(), req.branchOther(), errors);
		String cityOther = checkCode(Kind.CITY, "city", req.cityCode(), req.cityOther(), errors);

		ReferenceData.YearRange years = reference.batchYears();
		if (!years.contains(req.batchYear())) {
			errors.put("batchYear", "Enter a year from %d to %d".formatted(years.min(), years.max()));
		}

		if (!errors.isEmpty()) {
			throw new FieldErrorsException(errors);
		}
		String summary = req.experienceSummary() == null ? null : req.experienceSummary().strip();
		return new ProfileValues(name, req.degreeCode(), degreeOther, req.branchCode(), branchOther, req.batchYear(),
				req.aggregatePct(), req.cityCode(), cityOther,
				req.experienceMonths() == null ? 0 : req.experienceMonths(),
				summary == null || summary.isEmpty() ? null : summary);
	}

	/**
	 * Checks that {@code code} is an active entry of the list, and that "Other" comes with a
	 * description. Returns the tidied description to store (null unless the code is OTHER).
	 */
	private String checkCode(Kind kind, String field, String code, String other, Map<String, String> errors) {
		if (!reference.isActive(kind, code)) {
			errors.put(field + "Code", "Choose an option from the list");
			return null;
		}
		if (!ReferenceData.OTHER.equals(code)) {
			return null;
		}
		String text = tidy(other);
		if (text == null) {
			errors.put(field + "Other", "Tell us your " + field);
		}
		return text;
	}

	/** Trims and collapses runs of whitespace; blank becomes null. */
	private static String tidy(String s) {
		if (s == null) {
			return null;
		}
		String t = SPACES.matcher(s.strip()).replaceAll(" ");
		return t.isEmpty() ? null : t;
	}

	private ProfileResponse toResponse(SeekerProfile p) {
		return new ProfileResponse(p.getFullName(), p.getDegreeCode(), name(Kind.DEGREE, p.getDegreeCode()),
				p.getDegreeOther(), p.getBranchCode(), name(Kind.BRANCH, p.getBranchCode()), p.getBranchOther(),
				p.getBatchYear(), p.getAggregatePct(), p.getCityCode(), name(Kind.CITY, p.getCityCode()),
				p.getCityOther(), p.getExperienceMonths(), p.getExperienceSummary(), p.getUpdatedAt());
	}

	private String name(Kind kind, String code) {
		return reference.name(kind, code).orElse(code);
	}

	private static ApiException notFound() {
		return new ApiException(HttpStatus.NOT_FOUND, "PROFILE_NOT_FOUND", "You haven't set up your profile yet.");
	}

}
