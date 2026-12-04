package com.jobdrive.match;

import java.util.ArrayList;
import java.util.List;
import java.util.stream.Collectors;

import com.jobdrive.drive.DriveView;

/**
 * The pass/fail gate: degree, branch, batch year and minimum percentage. An empty rule means
 * "any". Each failure comes back as a sentence the seeker can act on.
 */
public final class Eligibility {

	private Eligibility() {
	}

	public static List<String> reasons(DriveView.RoleView role, SeekerFacts s) {
		List<String> out = new ArrayList<>();
		if (!role.degrees().isEmpty() && role.degrees().stream().noneMatch(d -> d.code().equals(s.degreeCode()))) {
			out.add("This role is for " + names(role.degrees()) + " graduates. Your degree is " + s.degreeName() + ".");
		}
		if (!role.branches().isEmpty() && role.branches().stream().noneMatch(b -> b.code().equals(s.branchCode()))) {
			out.add("This role is for " + names(role.branches()) + ". Your branch is " + s.branchName() + ".");
		}
		if (!role.batchYears().isEmpty() && !role.batchYears().contains(s.batchYear())) {
			out.add("This role is for the " + role.batchYears().stream().map(String::valueOf).collect(Collectors.joining(", "))
					+ " batch. You pass out in " + s.batchYear() + ".");
		}
		if (role.minPct() != null && s.aggregatePct().compareTo(role.minPct()) < 0) {
			out.add("This role needs at least " + role.minPct().stripTrailingZeros().toPlainString()
					+ "% aggregate. You have " + s.aggregatePct().stripTrailingZeros().toPlainString() + "%.");
		}
		return out;
	}

	private static String names(List<DriveView.Named> l) {
		List<String> n = l.stream().map(DriveView.Named::name).toList();
		if (n.size() == 1) {
			return n.getFirst();
		}
		return String.join(", ", n.subList(0, n.size() - 1)) + " or " + n.getLast();
	}

}
