"use strict";

(() => {
  const TAG_ID = "AW-18648870383";
  const CONVERSION_ID = "AW-18648870383/_PKTCIqM9tEdEO_bvLxF";
  const CONSENT_KEY = "tg-ads-consent-v1";
  const CONSENT_VERSION = 2;
  const REPO = "https://github.com/tgstation/tgstation";
  const CONTRIBUTION_ID = "AW-18648870383/2O5sCIrm8NgdEO_bvLxF";

  // Use the full send_to value for each action once it is configured.
  const destinations = new Map([
    ["https://www.byond.com/download", "AW-18648870383/HmSPCI3m8NgdEO_bvLxF"],
    ["https://discord.gg/tg13", "AW-18648870383/K6NLCIjn8NgdEO_bvLxF"],
    ["https://forums.tgstation13.org", "AW-18648870383/bvjnCIvn8NgdEO_bvLxF"],
    [REPO, "AW-18648870383/DmMlCOjn8NgdEO_bvLxF"],
    [`${REPO}/blob/master/.github/CONTRIBUTING.md`, CONTRIBUTION_ID],
    [`${REPO}/issues`, CONTRIBUTION_ID],
    ["https://opencollective.com/tgstation13", "AW-18648870383/6IfCCOvn8NgdEO_bvLxF"],
    ["https://wiki.tgstation13.org", "AW-18648870383/F-bqCO7n8NgdEO_bvLxF"]
  ]);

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
    if (saved?.choice === "denied") {
      consent = "denied";
    } else if (saved?.choice === "granted" && saved.version === CONSENT_VERSION) {
      consent = "granted";
    }
  } catch {
    // Measurement remains disabled if storage is unavailable.
  }

  function saveConsent(choice) {
    consent = choice;

    try {
      localStorage.setItem(CONSENT_KEY, JSON.stringify({
        choice,
        timestamp: new Date().toISOString(),
        version: CONSENT_VERSION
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

  // Measure link clicks without changing how the links open.
  function trackClick(event) {
    if (consent !== "granted" || !tagLoaded) return;
    if (!(event.target instanceof Element)) return;
    if (event.button !== (event.type === "auxclick" ? 1 : 0)) return;

    const link = event.target.closest("a[href]");
    if (!link?.closest(".Header__Nav, .About__Links, .AboutPage, .Servers")) return;

    const destination = link.origin === "https://wiki.tgstation13.org"
      ? link.origin
      : link.origin + link.pathname.replace(/\/$/, "");
    const sendTo = link.matches('a.Server[href^="byond://"]')
      ? CONVERSION_ID
      : destinations.get(destination);

    if (!sendTo) return;

    window.gtag("event", "conversion", {
      send_to: sendTo
    });
  }

  document.addEventListener("click", trackClick, true);
  document.addEventListener("auxclick", trackClick, true);
})();
