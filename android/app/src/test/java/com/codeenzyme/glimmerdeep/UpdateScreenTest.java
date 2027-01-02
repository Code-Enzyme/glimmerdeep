package com.codeenzyme.glimmerdeep;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertNull;
import static org.junit.Assert.assertTrue;

import android.os.Bundle;
import android.view.View;
import android.view.ViewGroup;
import android.widget.Button;

import androidx.activity.OnBackPressedCallback;
import androidx.appcompat.app.AppCompatActivity;

import org.junit.Before;
import org.junit.Test;
import org.junit.runner.RunWith;
import org.robolectric.Robolectric;
import org.robolectric.RobolectricTestRunner;
import org.robolectric.Shadows;
import org.robolectric.annotation.Config;

@RunWith(RobolectricTestRunner.class)
@Config(sdk = 34)
public class UpdateScreenTest {
    /** A plain activity with a stand-in for the game and its own Back. */
    public static class GameActivity extends AppCompatActivity {
        View game;
        int gameBacks;

        @Override
        protected void onCreate(Bundle saved) {
            setTheme(R.style.AppTheme_NoActionBar);
            super.onCreate(saved);
            game = new View(this);
            setContentView(game);
            getOnBackPressedDispatcher().addCallback(this, new OnBackPressedCallback(true) {
                @Override public void handleOnBackPressed() { gameBacks++; }
            });
        }
    }

    private GameActivity activity;
    private UpdateScreen screen;
    private int updates;

    @Before public void open() {
        activity = Robolectric.setupActivity(GameActivity.class);
        screen = new UpdateScreen(activity, activity.game, () -> updates++);
    }

    private Button button(View in) {
        if (in instanceof Button) return (Button) in;
        if (in instanceof ViewGroup) {
            for (int i = 0; i < ((ViewGroup) in).getChildCount(); i++) {
                Button found = button(((ViewGroup) in).getChildAt(i));
                if (found != null) return found;
            }
        }
        return null;
    }

    private Button button() { return button(activity.findViewById(android.R.id.content)); }

    @Test public void nothingShowsUntilAnUpdateIsNeeded() {
        assertNull(button());
        assertEquals(View.VISIBLE, activity.game.getVisibility());
        activity.getOnBackPressedDispatcher().onBackPressed();
        assertEquals(1, activity.gameBacks);
    }

    @Test public void itHidesTheGameAndItsButtonAsksForTheUpdate() {
        screen.cover(true);
        assertEquals(View.GONE, activity.game.getVisibility());
        assertEquals("Update now", button().getText().toString());
        button().performClick();
        assertEquals(1, updates);
    }

    @Test public void backLeavesTheAppInsteadOfReachingTheGame() {
        screen.cover(true);
        activity.getOnBackPressedDispatcher().onBackPressed();
        assertEquals(0, activity.gameBacks);
        assertTrue(Shadows.shadowOf(activity).isTaskMovedToBack());
        assertFalse(activity.isFinishing());
    }

    @Test public void theGameComesBackWhenNoUpdateIsNeeded() {
        screen.cover(true);
        screen.cover(false);
        assertNull(button());
        assertEquals(View.VISIBLE, activity.game.getVisibility());
    }
}
