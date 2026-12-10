package com.godot.game;

import android.database.Cursor;
import android.net.Uri;
import android.provider.OpenableColumns;

/** What a file picked through Android's picker is called (its content:// URI only gives a number). */
public class FileTool {
	public static String displayName(String uri) {
		GodotApp app = GodotApp.current;
		if (app == null || uri == null || !uri.startsWith("content://")) {
			return "";
		}
		try (Cursor c = app.getContentResolver().query(Uri.parse(uri), new String[] {OpenableColumns.DISPLAY_NAME}, null, null, null)) {
			if (c != null && c.moveToFirst() && !c.isNull(0)) {
				return c.getString(0);
			}
		} catch (Exception e) {
			return "";
		}
		return "";
	}
}
