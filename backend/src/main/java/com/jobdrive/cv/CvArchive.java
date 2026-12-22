package com.jobdrive.cv;

/** Reads CV files that were moved out of the database into the site's Google Drive (D-82). */
public interface CvArchive {

	/** @throws com.jobdrive.common.ApiException CV_TEMPORARILY_UNAVAILABLE when Google can't be reached */
	byte[] fetch(String fileId);

}
