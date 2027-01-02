package com.codeenzyme.glimmerdeep;

import android.app.Activity;
import android.content.ActivityNotFoundException;
import android.content.Intent;
import android.content.IntentSender;
import android.net.ConnectivityManager;
import android.net.NetworkCapabilities;
import android.net.Uri;

import com.google.android.play.core.appupdate.AppUpdateInfo;
import com.google.android.play.core.appupdate.AppUpdateManager;
import com.google.android.play.core.appupdate.AppUpdateManagerFactory;
import com.google.android.play.core.appupdate.AppUpdateOptions;
import com.google.android.play.core.install.model.AppUpdateType;
import com.google.android.play.core.install.model.UpdateAvailability;

import java.util.function.Consumer;

/** Google Play's in-app updates. */
final class GooglePlayUpdates implements RequiredUpdate.Source {
    private static final AppUpdateOptions FULL_SCREEN = AppUpdateOptions.defaultOptions(AppUpdateType.IMMEDIATE);

    /** Nothing reads the result: what came of it shows in the next check. */
    private static final int REQUEST = 7301;

    private final Activity activity;
    private final AppUpdateManager manager;

    GooglePlayUpdates(Activity activity) {
        this(activity, AppUpdateManagerFactory.create(activity));
    }

    GooglePlayUpdates(Activity activity, AppUpdateManager manager) {
        this.activity = activity;
        this.manager = manager;
    }

    @Override
    public void check(Consumer<RequiredUpdate.Status> answer) {
        ask(info -> answer.accept(info == null ? null : statusOf(info.updateAvailability())));
    }

    private static RequiredUpdate.Status statusOf(int availability) {
        switch (availability) {
            case UpdateAvailability.UPDATE_AVAILABLE:
                return RequiredUpdate.Status.AVAILABLE;
            case UpdateAvailability.DEVELOPER_TRIGGERED_UPDATE_IN_PROGRESS:
                return RequiredUpdate.Status.IN_PROGRESS;
            case UpdateAvailability.UPDATE_NOT_AVAILABLE:
                return RequiredUpdate.Status.NONE;
            default:
                return null;
        }
    }

    // Google Play's answer works for one opening only, so this asks again.
    @Override
    public void open(Consumer<Boolean> opened) {
        ask(info -> opened.accept(info != null && start(info)));
    }

    private boolean start(AppUpdateInfo info) {
        if (!info.isUpdateTypeAllowed(AppUpdateType.IMMEDIATE) || activity.isFinishing()) return false;
        try {
            return manager.startUpdateFlowForResult(info, activity, FULL_SCREEN, REQUEST);
        } catch (IntentSender.SendIntentException | RuntimeException e) {
            return false;
        }
    }

    /** Google Play can answer from memory while offline, when nobody could update. */
    private void ask(Consumer<AppUpdateInfo> answer) {
        if (!online()) {
            answer.accept(null);
            return;
        }
        manager.getAppUpdateInfo().addOnSuccessListener(answer::accept).addOnFailureListener(e -> answer.accept(null));
    }

    private boolean online() {
        ConnectivityManager network = activity.getSystemService(ConnectivityManager.class);
        NetworkCapabilities now = network.getNetworkCapabilities(network.getActiveNetwork());
        return now != null && now.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED);
    }

    /** The app's page in Google Play, for a phone where the update can't open inside the app. */
    static void openStorePage(Activity activity) {
        String id = activity.getPackageName();
        if (!open(activity, "market://details?id=" + id)) open(activity, "https://play.google.com/store/apps/details?id=" + id);
    }

    private static boolean open(Activity activity, String page) {
        try {
            activity.startActivity(new Intent(Intent.ACTION_VIEW, Uri.parse(page)));
            return true;
        } catch (ActivityNotFoundException e) {
            return false;
        }
    }
}
