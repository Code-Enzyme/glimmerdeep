package com.codeenzyme.glimmerdeep;

import java.util.function.Consumer;
import java.util.function.LongSupplier;

/**
 * Keeps old versions from being used: once Google Play has a newer one for this phone, the update screen covers the
 * game. Without a clear answer it lets people in, since they couldn't update.
 */
final class RequiredUpdate {
    enum Status { NONE, AVAILABLE, IN_PROGRESS }

    /**
     * Google Play's answers about newer versions, cut down to what the rules need, so the rules run in JVM tests.
     * Answers come on the main thread.
     */
    interface Source {
        /** Null when Google Play can't say: no connection, or the app wasn't installed from there. */
        void check(Consumer<Status> answer);

        /** Opens Google Play's full-screen update, which restarts the app when it's done. Answers false if it can't. */
        void open(Consumer<Boolean> opened);
    }

    private static final long ASK_EVERY_MS = 60 * 60 * 1000L;

    private final Source source;
    private final Consumer<Boolean> cover;
    private final Runnable openStorePage;
    private final LongSupplier now;
    private boolean needed;
    private boolean opened;
    private Long answeredAt;

    /** @param cover shows the update screen over the game (true) or takes it away (false) */
    RequiredUpdate(Source source, Consumer<Boolean> cover, Runnable openStorePage, LongSupplier now) {
        this.source = source;
        this.cover = cover;
        this.openStorePage = openStorePage;
        this.now = now;
    }

    /**
     * Call each time the app comes to the front. Asks at most once an hour, so nobody loses their place by coming back
     * from a payment or an ad; while an update is needed it asks every time. Google Play's update opens by itself the
     * first time, and again if one was left half-way.
     */
    void appInFront() {
        if (!needed && answeredAt != null) {
            long since = now.getAsLong() - answeredAt;
            if (since >= 0 && since < ASK_EVERY_MS) return;
        }
        source.check(status -> {
            answeredAt = status == null ? null : now.getAsLong();
            boolean need = status == Status.AVAILABLE || status == Status.IN_PROGRESS;
            if (need != needed) cover.accept(need);
            needed = need;
            if (need && (!opened || status == Status.IN_PROGRESS)) {
                opened = true;
                source.open(ignored -> {});
            }
        });
    }

    /** The update screen's button. */
    void update() {
        source.open(ok -> {
            if (!ok) openStorePage.run();
        });
    }
}
