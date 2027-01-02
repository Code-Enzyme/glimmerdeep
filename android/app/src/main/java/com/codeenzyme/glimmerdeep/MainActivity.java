package com.codeenzyme.glimmerdeep;

import android.os.Bundle;

import com.getcapacitor.BridgeActivity;

public class MainActivity extends BridgeActivity {
    /** Blocks an old version once Google Play has a newer one. */
    private RequiredUpdate update;

    @Override
    public void onCreate(Bundle savedInstanceState) {
        registerPlugin(BillingPlugin.class);   // Google Play Billing (SPEC section 14); local plugins register before super
        registerPlugin(SaveFilePlugin.class);  // the second copy of the save (SPEC section 16)
        registerPlugin(SpeechPlugin.class);    // Board talk's voice (SPEC section 28)
        super.onCreate(savedInstanceState);
        if (!BuildConfig.DEBUG) {  // a debug build isn't in Google Play
            UpdateScreen screen = new UpdateScreen(this, getBridge().getWebView(), () -> update.update());
            update = new RequiredUpdate(new GooglePlayUpdates(this), screen::cover, () -> GooglePlayUpdates.openStorePage(this), System::currentTimeMillis);
        }
    }

    @Override
    public void onResume() {
        super.onResume();
        if (update != null) update.appInFront();
    }
}
