"use strict";

(() => {
  const TAG_ID = "AW-18648870383";
  const CONVERSION_ID = "AW-18648870383/_PKTCIqM9tEdEO_bvLxF";
  const CONSENT_KEY = "tg-ads-consent-v1";

  const denied = {
    ad_storage: "denied",
    ad_user_data: "denied",
    ad_personalization: "denied",
    analytics_storage: "denied"
  };

  const granted = {
    ...denied,
    ad_storage: "granted",
    ad_user_data: "granted"
  };

  const prompt = document.getElementById("ads-consent");
  const accept = document.getElementById("ads-accept");
  const decline = document.getElementById("ads-decline");
  const preferences = document.getElementById("ads-preferences");

  let consent = null;
  let tagLoaded = false;

  // Restore the visitor's previous preference.
  try {
    const saved = JSON.parse(localStorage.getItem(CONSENT_KEY));
    consent = saved?.choice ?? null;
  } catch {
    // Measurement remains disabled if storage is unavailable.
  }

  function saveConsent(choice) {
    consent = choice;

    try {
      localStorage.setItem(CONSENT_KEY, JSON.stringify({
        choice,
        timestamp: new Date().toISOString(),
        version: 1
      }));
      return true;
    } catch {
      return false;
    }
  }

  // Detect visitors arriving through Google advertisements.
  const params = new URLSearchParams(window.location.search);

  const adArrival =
    params.has("gclid") ||
    params.has("gbraid") ||
    params.has("wbraid") ||
    params.get("tg_ad") === "1";

  function loadGoogleTag() {
    if (tagLoaded || consent !== "granted") return;

    window.dataLayer = window.dataLayer || [];

    window.gtag = function () {
      window.dataLayer.push(arguments);
    };

    window.gtag("consent", "default", denied);
    window.gtag("consent", "update", granted);
    window.gtag("js", new Date());

    window.gtag("config", TAG_ID, {
      allow_ad_personalization_signals: false
    });

    const script = document.createElement("script");
    script.async = true;
    script.src =
      "https://www.googletagmanager.com/gtag/js?id=" + TAG_ID;

    document.head.appendChild(script);
    tagLoaded = true;
  }

  function clearAdvertisingCookies() {
    for (const cookie of document.cookie.split(";")) {
      const name = cookie.split("=")[0].trim();

      if (!name.startsWith("_gcl_")) continue;

      document.cookie =
        name + "=; Max-Age=0; Path=/";

      document.cookie =
        name + "=; Max-Age=0; Path=/; Domain=tgstation13.org";
    }
  }

  // Only automatically show the prompt to advertising visitors
  // who have not already made a choice.
  if (consent === "granted") {
    loadGoogleTag();
  } else if (consent === null && adArrival) {
    prompt.hidden = false;
  }

  accept.addEventListener("click", () => {
    saveConsent("granted");
    prompt.hidden = true;
    loadGoogleTag();
  });

  decline.addEventListener("click", () => {
    const saved = saveConsent("denied");
    prompt.hidden = true;

    if (tagLoaded) {
      window.gtag("consent", "update", denied);
      clearAdvertisingCookies();

      // Unload Google's script by reloading the page after
      // the withdrawn preference has been saved.
      if (saved) {
        window.location.reload();
      }
    }
  });

  preferences.addEventListener("click", () => {
    prompt.hidden = !prompt.hidden;
  });

  // Track existing server cards without modifying their links
  // or interfering with BYOND's native protocol handling.
  document.addEventListener("click", (event) => {
    if (consent !== "granted" || !tagLoaded) return;
    if (!(event.target instanceof Element)) return;

    const server = event.target.closest(
      'a.Server[href^="byond://"]'
    );

    if (!server) return;

    window.gtag("event", "conversion", {
      send_to: CONVERSION_ID
    });
  }, true);
})();
