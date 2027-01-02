package com.codeenzyme.glimmerdeep;

import android.content.res.ColorStateList;
import android.graphics.Typeface;
import android.view.Gravity;
import android.view.View;
import android.view.ViewGroup;
import android.widget.Button;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;

import androidx.activity.ComponentActivity;
import androidx.activity.OnBackPressedCallback;
import androidx.core.view.ViewCompat;

/**
 * All an old version shows once Google Play has a newer one. It is the phone's own views, not the game's, so it stays
 * in front whatever the game does. Google Play's update opens over it, so this is for people who close that.
 */
final class UpdateScreen {
    private final ComponentActivity activity;
    private final View game;
    private final Runnable onUpdate;
    private View screen;

    /** Back leaves the app, as it would from a first screen. Added last, so it comes before the game's own Back. */
    private final OnBackPressedCallback back = new OnBackPressedCallback(false) {
        @Override
        public void handleOnBackPressed() {
            activity.moveTaskToBack(true);
        }
    };

    UpdateScreen(ComponentActivity activity, View game, Runnable onUpdate) {
        this.activity = activity;
        this.game = game;
        this.onUpdate = onUpdate;
        activity.getOnBackPressedDispatcher().addCallback(activity, back);
    }

    /** Hiding the game also stops it: its page sees itself go to the background. */
    void cover(boolean covered) {
        if (covered && screen == null) {
            screen = build();
            activity.addContentView(screen, new ViewGroup.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT));
        } else if (!covered && screen != null) {
            ((ViewGroup) screen.getParent()).removeView(screen);
            screen = null;
        }
        game.setVisibility(covered ? View.GONE : View.VISIBLE);
        back.setEnabled(covered);
    }

    private View build() {
        LinearLayout column = new LinearLayout(activity);
        column.setOrientation(LinearLayout.VERTICAL);
        column.setGravity(Gravity.CENTER);
        column.setPadding(dp(32), dp(64), dp(32), dp(64));

        TextView title = text(R.string.update_title, 26);
        title.setTypeface(Typeface.DEFAULT_BOLD);
        ViewCompat.setAccessibilityHeading(title, true);
        column.addView(title);

        TextView body = text(R.string.update_body, 17);
        body.setPadding(0, dp(12), 0, dp(28));
        column.addView(body);

        Button update = new Button(activity);
        update.setText(R.string.update_action);
        update.setTextSize(18);
        update.setAllCaps(false);
        update.setTypeface(Typeface.DEFAULT_BOLD);
        update.setTextColor(activity.getColor(R.color.colorPrimaryDark));
        update.setBackgroundTintList(ColorStateList.valueOf(activity.getColor(R.color.colorAccent)));
        update.setMinHeight(dp(56));
        update.setMinWidth(dp(220));
        update.setOnClickListener(v -> onUpdate.run());
        column.addView(update, new LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT));

        // Scrolls, so the button can be reached at the largest text sizes.
        ScrollView page = new ScrollView(activity);
        page.setFillViewport(true);
        page.setClickable(true);
        page.setBackgroundColor(activity.getColor(R.color.glimmer_plum));
        page.addView(column);
        return page;
    }

    private TextView text(int words, int size) {
        TextView view = new TextView(activity);
        view.setText(words);
        view.setTextSize(size);
        view.setTextColor(activity.getColor(R.color.glimmer_paper));
        view.setGravity(Gravity.CENTER);
        return view;
    }

    private int dp(int size) {
        return Math.round(size * activity.getResources().getDisplayMetrics().density);
    }
}
