package com.codeenzyme.glimmerdeep;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertTrue;

import com.codeenzyme.glimmerdeep.RequiredUpdate.Status;

import org.junit.Test;

import java.util.function.Consumer;

public class RequiredUpdateTest {
    /** Stands in for Google Play. */
    private static final class FakePlay implements RequiredUpdate.Source {
        Status status = Status.NONE;
        boolean canOpen = true;
        int checks;
        int openings;

        @Override public void check(Consumer<Status> answer) { checks++; answer.accept(status); }
        @Override public void open(Consumer<Boolean> opened) { if (canOpen) openings++; opened.accept(canOpen); }
    }

    private final FakePlay play = new FakePlay();
    private boolean covered;
    private int storePages;
    private long time = 1_000_000_000L;
    private final RequiredUpdate update = new RequiredUpdate(play, on -> covered = on, () -> storePages++, () -> time);

    private void pass(int minutes) { time += minutes * 60_000L; }

    @Test public void theNewestVersionOpensAsUsual() {
        update.appInFront();
        assertFalse(covered);
        assertEquals(0, play.openings);
    }

    @Test public void aNewerVersionCoversTheGameAndOpensGooglePlaysUpdate() {
        play.status = Status.AVAILABLE;
        update.appInFront();
        assertTrue(covered);
        assertEquals(1, play.openings);
    }

    @Test public void closingGooglePlaysUpdateLeavesTheGameCoveredWithAButton() {
        play.status = Status.AVAILABLE;
        update.appInFront();
        update.appInFront();   // back from Google Play without updating
        assertTrue(covered);
        assertEquals(1, play.openings);
        update.update();
        assertEquals(2, play.openings);
        assertEquals(0, storePages);
    }

    @Test public void anUpdateLeftHalfWayOpensAgain() {
        play.status = Status.AVAILABLE;
        update.appInFront();
        play.status = Status.IN_PROGRESS;
        update.appInFront();
        assertTrue(covered);
        assertEquals(2, play.openings);
    }

    @Test public void theButtonOpensTheStorePageWhenTheUpdateCannotOpenInTheApp() {
        play.status = Status.AVAILABLE;
        play.canOpen = false;
        update.appInFront();
        assertEquals(0, storePages);
        update.update();
        assertEquals(1, storePages);
    }

    @Test public void asksAtMostOnceAnHour() {
        update.appInFront();
        play.status = Status.AVAILABLE;
        pass(59);
        update.appInFront();   // back from a payment or an ad
        assertFalse(covered);
        assertEquals(1, play.checks);
        pass(1);
        update.appInFront();
        assertTrue(covered);
    }

    @Test public void noAnswerLetsPeopleInAndIsAskedAgainNextTime() {
        play.status = null;
        update.appInFront();
        assertFalse(covered);
        play.status = Status.AVAILABLE;
        update.appInFront();
        assertTrue(covered);
    }

    @Test public void aWithdrawnUpdateOrALostConnectionUncoversTheGame() {
        for (Status answer : new Status[] { Status.NONE, null }) {
            play.status = Status.AVAILABLE;
            pass(60);
            update.appInFront();
            assertTrue(covered);
            play.status = answer;
            update.appInFront();
            assertFalse(covered);
        }
    }
}
