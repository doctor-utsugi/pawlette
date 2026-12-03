package com.godot.game;

import android.graphics.Bitmap;
import android.graphics.BitmapFactory;

import androidx.print.PrintHelper;

/** Android's print dialog for a picture of the page, fitted to the paper. */
public class PrintTool {
	public static boolean printImage(String path, String name) {
		GodotApp app = GodotApp.current;
		Bitmap page = BitmapFactory.decodeFile(path);
		if (app == null || page == null) {
			return false;
		}
		app.runOnUiThread(() -> {
			PrintHelper helper = new PrintHelper(app);
			helper.setScaleMode(PrintHelper.SCALE_MODE_FIT);
			helper.setOrientation(page.getWidth() > page.getHeight() ? PrintHelper.ORIENTATION_LANDSCAPE : PrintHelper.ORIENTATION_PORTRAIT);
			helper.printBitmap(name, page);
		});
		return true;
	}
}
