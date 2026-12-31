package com.godot.game;

import android.app.Activity;
import android.content.ClipData;
import android.content.Intent;
import android.net.Uri;
import androidx.core.content.ContextCompat;
import androidx.core.content.FileProvider;
import androidx.credentials.*;
import androidx.credentials.exceptions.GetCredentialException;
import com.android.billingclient.api.*;
import com.google.android.gms.ads.*;
import com.google.android.gms.ads.interstitial.*;
import com.google.android.gms.ads.rewarded.*;
import com.google.android.libraries.identity.googleid.*;
import com.google.android.ump.*;
import org.godotengine.godot.Godot;
import org.godotengine.godot.plugin.*;
import java.io.File;
import java.util.*;

/** Android-only operations. The Go server owns all purchases and rewarded credits. */
public final class Galatama extends GodotPlugin {
    public Galatama(Godot godot) { super(godot); }
    @Override public String getPluginName() { return "Galatama"; }
    @Override public Set<SignalInfo> getPluginSignals() {
        return Collections.singleton(new SignalInfo("mobile_event", String.class, String.class, String.class, String.class));
    }
    private void event(String kind, String a, String b, String c) {
        runOnRenderThread(() -> emitSignal("mobile_event", kind, a, b, c));
    }
    private void error(String msg) { event("error", msg, "", ""); }

    @UsedByGodot public void share_trophy(String filename, String caption) {
        runOnUiThread(() -> {
            Activity host = getActivity();
            if (host == null || !filename.matches("galatama_babon_[0-9]+\\.png")) {
                event("share_failed", "", "", "");
                return;
            }
            // Godot's manifest already registers a FileProvider for app-private files.
            File photo = new File(new File(host.getFilesDir(), "babon_photos"), filename);
            try {
                if (!photo.isFile()) {
                    event("share_failed", "", "", "");
                    return;
                }
                Uri uri = FileProvider.getUriForFile(host, host.getPackageName() + ".fileprovider", photo);
                Intent share = new Intent(Intent.ACTION_SEND).setType("image/png")
                    .putExtra(Intent.EXTRA_STREAM, uri)
                    .putExtra(Intent.EXTRA_TEXT, caption)
                    .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
                share.setClipData(ClipData.newUri(host.getContentResolver(), filename, uri));
                host.startActivity(Intent.createChooser(share, null));
            } catch (RuntimeException e) {
                event("share_failed", "", "", "");
            }
        });
    }

    @UsedByGodot public void google(String webClient, String purpose) {
        runOnUiThread(() -> {
            Activity host = getActivity();
            if (host == null || webClient.isEmpty()) return;
            GetCredentialRequest request = new GetCredentialRequest.Builder()
                .addCredentialOption(new GetSignInWithGoogleOption.Builder(webClient).build()).build();
            CredentialManager.create(host).getCredentialAsync(host, request, null,
                ContextCompat.getMainExecutor(host), new CredentialManagerCallback<GetCredentialResponse, GetCredentialException>() {
                @Override public void onResult(GetCredentialResponse response) {
                    try {
                        GoogleIdTokenCredential token = GoogleIdTokenCredential.createFrom(response.getCredential().getData());
                        event("google", purpose, token.getIdToken(), "");
                    } catch (Exception e) { error("Google tidak mengembalikan identitas yang valid."); }
                }
                @Override public void onError(GetCredentialException e) { error("Login Google dibatalkan atau akun tidak tersedia."); }
            });
        });
    }

    private BillingClient billing;
    private String account = "";
    private final Map<String, ProductDetails> products = new HashMap<>();
    private final Set<String> consuming = new HashSet<>();
    private boolean connecting;
    private static final String INAPP = BillingClient.ProductType.INAPP;
    private static final List<String> SKUS = Arrays.asList("com.galatama.diamonds_60", "com.galatama.diamonds_330",
        "com.galatama.starter_pack", "com.galatama.tickets_5", "com.galatama.vip_monthly");

    @UsedByGodot public void connect_play(String accountHash) {
        runOnUiThread(() -> {
            account = accountHash;
            if (account.isEmpty()) return;
            if (billing == null) {
                billing = BillingClient.newBuilder(getActivity()).setListener(this::deliver)
                    .enablePendingPurchases(PendingPurchasesParams.newBuilder().enableOneTimeProducts().build())
                    .enableAutoServiceReconnection().build();
            }
            if (billing.isReady()) { refresh(); return; }
            if (connecting) return;
            connecting = true;
            billing.startConnection(new BillingClientStateListener() {
                @Override public void onBillingSetupFinished(BillingResult result) {
                    connecting = false;
                    if (result.getResponseCode() == BillingClient.BillingResponseCode.OK) refresh();
                }
                @Override public void onBillingServiceDisconnected() { connecting = false; }
            });
        });
    }

    @Override public void onMainResume() {
        if (billing != null && !account.isEmpty()) connect_play(account);
    }
    @Override public void onMainDestroy() {
        if (billing != null) billing.endConnection();
        billing = null;
        account = "";
    }
    private void refresh() {
        if (billing == null || account.isEmpty()) return;
        billing.queryPurchasesAsync(QueryPurchasesParams.newBuilder().setProductType(INAPP).build(), this::deliver);
        List<QueryProductDetailsParams.Product> requested = new ArrayList<>();
        for (String sku : SKUS) requested.add(QueryProductDetailsParams.Product.newBuilder()
            .setProductId(sku).setProductType(INAPP).build());
        billing.queryProductDetailsAsync(QueryProductDetailsParams.newBuilder().setProductList(requested).build(),
            (result, available) -> runOnUiThread(() -> {
                products.clear();
                for (ProductDetails item : available.getProductDetailsList()) {
                    ProductDetails.OneTimePurchaseOfferDetails offer = item.getOneTimePurchaseOfferDetails();
                    if (offer == null) continue;
                    products.put(item.getProductId(), item);
                    event("product", item.getProductId(), item.getName(), offer.getFormattedPrice());
                }
            }));
    }

    private void deliver(BillingResult result, List<Purchase> purchases) {
        if (result.getResponseCode() != BillingClient.BillingResponseCode.OK || purchases == null) return;
        for (Purchase p : purchases) {
            if (p.getPurchaseState() != Purchase.PurchaseState.PURCHASED || p.getProducts().size() != 1) continue;
            AccountIdentifiers ids = p.getAccountIdentifiers();
            if (ids == null || ids.getObfuscatedAccountId() == null) continue;
            event("purchase", p.getProducts().get(0), p.getPurchaseToken(), ids.getObfuscatedAccountId());
        }
    }

    @UsedByGodot public void purchase(String sku) {
        runOnUiThread(() -> {
            ProductDetails product = products.get(sku);
            if (product == null || billing == null || account.isEmpty()) return;
            BillingFlowParams.ProductDetailsParams.Builder line = BillingFlowParams.ProductDetailsParams.newBuilder()
                .setProductDetails(product);
            String token = product.getOneTimePurchaseOfferDetails().getOfferToken();
            if (token != null && !token.isEmpty()) line.setOfferToken(token);
            BillingFlowParams flow = BillingFlowParams.newBuilder().setObfuscatedAccountId(account)
                .setProductDetailsParamsList(Collections.singletonList(line.build())).build();
            if (billing.launchBillingFlow(getActivity(), flow).getResponseCode() != BillingClient.BillingResponseCode.OK)
                error("Google Play belum siap. Buka kembali toko.");
        });
    }

    // All five SKUs are one-time consumables, including the fixed 30-day pass.
    @UsedByGodot public void consume(String token) {
        runOnUiThread(() -> {
            if (billing == null || !consuming.add(token)) return;
            billing.consumeAsync(ConsumeParams.newBuilder().setPurchaseToken(token).build(),
                (result, ignored) -> runOnUiThread(() -> {
                    consuming.remove(token);
                    if (result.getResponseCode() != BillingClient.BillingResponseCode.OK &&
                        result.getResponseCode() != BillingClient.BillingResponseCode.ITEM_NOT_OWNED)
                        error("Konfirmasi pembelian akan dicoba lagi saat game dibuka.");
                }));
        });
    }

    private ConsentInformation consent;
    private boolean initialized, showing, earned;
    private InterstitialAd interstitial;
    private String interstitialUnit = "";

    @UsedByGodot public void request_ads() {
        runOnUiThread(() -> {
            Activity host = getActivity();
            if (host == null) return;
            consent = UserMessagingPlatform.getConsentInformation(host);
            consent.requestConsentInfoUpdate(host, new ConsentRequestParameters.Builder().build(),
                () -> UserMessagingPlatform.loadAndShowConsentFormIfRequired(host, ignored -> evaluateConsent()),
                ignored -> evaluateConsent());
        });
    }
    @UsedByGodot public void privacy_options() {
        runOnUiThread(() -> UserMessagingPlatform.showPrivacyOptionsForm(getActivity(), ignored -> evaluateConsent()));
    }
    private boolean permitted() { return consent != null && consent.canRequestAds(); }
    private void evaluateConsent() {
        String options = consent.getPrivacyOptionsRequirementStatus() ==
            ConsentInformation.PrivacyOptionsRequirementStatus.REQUIRED ? "yes" : "no";
        if (!permitted()) { interstitial = null; event("ads", "no", options, ""); return; }
        if (initialized) { event("ads", "yes", options, ""); return; }
        MobileAds.initialize(getActivity(), status -> runOnUiThread(() -> {
            initialized = true;
            event("ads", permitted() ? "yes" : "no", options, "");
        }));
    }
    private FullScreenContentCallback callbacks(String kind, String player, String data) {
        return new FullScreenContentCallback() {
            @Override public void onAdDismissedFullScreenContent() {
                showing = false;
                event(kind, player, data, earned ? "earned" : "");
            }
            @Override public void onAdFailedToShowFullScreenContent(AdError e) {
                showing = false;
                error("Iklan belum tersedia.");
                event(kind, player, data, earned ? "earned" : "");
            }
        };
    }
    @UsedByGodot public void reward(String unit, String player, String data) {
        runOnUiThread(() -> {
            if (!permitted() || showing || player.isEmpty() || getActivity() == null) {
                event("reward_closed", player, data, "");
                return;
            }
            earned = false;
            showing = true;
            RewardedAd.load(getActivity(), unit, new AdRequest.Builder().build(), new RewardedAdLoadCallback() {
                @Override public void onAdLoaded(RewardedAd ad) {
                    if (!permitted() || getActivity() == null || getActivity().isFinishing()) {
                        showing = false;
                        event("reward_closed", player, data, "");
                        return;
                    }
                    ad.setServerSideVerificationOptions(new ServerSideVerificationOptions.Builder()
                        .setUserId(player).setCustomData(data).build());
                    ad.setFullScreenContentCallback(callbacks("reward_closed", player, data));
                    ad.show(getActivity(), item -> {
                        earned = true;
                        event("earned", player, data, "");
                    });
                }
                @Override public void onAdFailedToLoad(LoadAdError e) {
                    showing = false;
                    event("reward_closed", player, data, "");
                    error("Iklan belum tersedia. Coba lagi nanti.");
                }
            });
        });
    }
    @UsedByGodot public void load_interstitial_ad(String unit) {
        runOnUiThread(() -> {
            if (!permitted()) return;
            interstitialUnit = unit;
            InterstitialAd.load(getActivity(), unit, new AdRequest.Builder().build(), new InterstitialAdLoadCallback() {
                @Override public void onAdLoaded(InterstitialAd ad) { if (permitted()) interstitial = ad; }
            });
        });
    }
    @UsedByGodot public void show_interstitial_ad(String unit) {
        runOnUiThread(() -> {
            if (!permitted() || showing || interstitial == null || !unit.equals(interstitialUnit)) return;
            InterstitialAd ad = interstitial;
            interstitial = null;
            showing = true;
            ad.setFullScreenContentCallback(callbacks("interstitial_closed", "", ""));
            ad.show(getActivity());
        });
    }
}
