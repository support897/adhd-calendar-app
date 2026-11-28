/* Pace web layer. Auth providers reuse the proven door flow from app.js;
   layout adapts the approved screens without changing their screen code. */
(function () {
  "use strict";

  var PACE_FB = window.PaceFB || {};
  var originalRender = render;
  var originalSettings = SC.settings;
  var scriptLoads = window.__paceWebScriptLoads || (window.__paceWebScriptLoads = {});

  function esc(value) {
    return String(value == null ? "" : value).replace(/[&<>"']/g, function (c) {
      return { "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c];
    });
  }

  function paceError(error) {
    try { return PACE_FB.userError ? PACE_FB.userError(error) : "Something did not work. Try again."; }
    catch (e) { return "Something did not work. Try again."; }
  }

  function paceAuthToast(message) {
    if (typeof toast === "function") toast(message);
  }

  function loadProviderScript(url, ready) {
    if (ready()) return Promise.resolve();
    if (scriptLoads[url]) return scriptLoads[url];
    scriptLoads[url] = new Promise(function (resolve, reject) {
      var script = document.createElement("script");
      script.src = url;
      script.async = true;
      script.onload = function () { ready() ? resolve() : reject(new Error("Provider did not start.")); };
      script.onerror = function () { reject(new Error("Provider did not load.")); };
      document.head.appendChild(script);
    }).catch(function (error) {
      delete scriptLoads[url];
      throw error;
    });
    return scriptLoads[url];
  }

  function providerName(fallback) {
    try {
      var pending = localStorage.getItem("pace-pending-name");
      if (pending) return pending.slice(0, 60);
    } catch (e) {}
    return fallback || "";
  }

  function hasPaceContent(root) {
    if (!root || typeof root !== "object") return false;
    if (root.welcomed) return true;
    return ["tasks", "goals", "habits", "todos"].some(function (key) {
      return Array.isArray(root[key]) && root[key].length > 0;
    });
  }

  function stateRoot(documentData) {
    if (!documentData || typeof documentData.stateJson !== "string") return null;
    try { return JSON.parse(documentData.stateJson); } catch (e) { return null; }
  }

  function acceptSession(firebaseSession, restored) {
    if (!firebaseSession || !firebaseSession.uid) return Promise.resolve(false);
    var name = providerName(firebaseSession.name || firebaseSession.displayName || "");
    var session = {
      uid: String(firebaseSession.uid),
      email: String(firebaseSession.email || ""),
      name: String(name || "")
    };
    window.PaceAuth = { uid: session.uid, email: session.email, name: session.name };

    try {
      if (typeof window.onPaceSignedIn === "function") window.onPaceSignedIn(session);
    } catch (e) {}

    if (restored) {
      S.scr = "today";
      if (session.name) S.name = session.name;
      render();
    }

    var path = "users/" + encodeURIComponent(session.uid) + "/data/state";
    var read = PACE_FB.fsGet ? PACE_FB.fsGet(path) : Promise.resolve(null);
    return Promise.resolve(read).then(function (documentData) {
      var root = stateRoot(documentData);
      var storedName = root && (root.profileName || (root.settings && root.settings.profileName));
      if (storedName) {
        session.name = String(storedName).slice(0, 60);
        window.PaceAuth = { uid: session.uid, email: session.email, name: session.name };
        S.name = session.name;
      } else if (!session.name) {
        S.name = "";
      } else {
        S.name = session.name;
      }
      go(hasPaceContent(root) ? "today" : "tour");
      return true;
    }).catch(function (error) {
      if (PACE_FB.session && !PACE_FB.session()) {
        window.PaceAuth = null;
        go("door");
        return false;
      }
      paceAuthToast(paceError(error));
      go("tour");
      return false;
    });
  }

  function completeSignIn(firebaseSession, name) {
    closeSheets();
    if (name) {
      try { localStorage.setItem("pace-pending-name", String(name).slice(0, 60)); } catch (e) {}
    }
    return acceptSession(firebaseSession, false);
  }

  function setEmailStatus(message) {
    var status = document.getElementById("paceEmailStatus");
    if (status) status.textContent = message || "";
  }

  function emailValues() {
    return {
      email: (document.getElementById("paceEmail") || {}).value || "",
      password: (document.getElementById("pacePassword") || {}).value || ""
    };
  }

  function paceEmailSubmit(action) {
    var values = emailValues();
    var email = values.email.trim();
    if (!email || !values.password) {
      setEmailStatus("Add your email and password first.");
      return;
    }
    var method = action === "create" ? PACE_FB.emailSignUp : PACE_FB.emailSignIn;
    if (!method) {
      setEmailStatus("Email sign-in is not ready yet.");
      return;
    }
    setEmailStatus(action === "create" ? "Creating your account…" : "Signing in…");
    Promise.resolve().then(function () { return method.call(PACE_FB, email, values.password); })
      .then(function (session) { return completeSignIn(session); })
      .catch(function (error) { setEmailStatus(paceError(error)); });
  }

  function paceResetPassword() {
    var email = emailValues().email.trim();
    if (!email) {
      setEmailStatus("Type your email above first, then tap Forgot password.");
      return;
    }
    if (!PACE_FB.sendPasswordReset) {
      setEmailStatus("Password reset is not ready yet.");
      return;
    }
    setEmailStatus("Sending the reset link…");
    PACE_FB.sendPasswordReset(email)
      .then(function () { setEmailStatus("Reset email sent. Follow its link, then sign in here."); })
      .catch(function (error) { setEmailStatus(paceError(error)); });
  }

  function paceOpenEmail() {
    closeSheets();
    sheet(`<div class="pace-email-sheet" id="paceEmailSheet">
      <div class="eyebrow">Your Pace account</div>
      <h2 class="mt1">Use email</h2>
      <label class="pace-field mt2" for="paceEmail">Email<input id="paceEmail" type="email" autocomplete="email" inputmode="email" placeholder="you@example.com"></label>
      <label class="pace-field mt1" for="pacePassword">Password<input id="pacePassword" type="password" autocomplete="current-password" placeholder="At least 6 characters"></label>
      <p id="paceEmailStatus" class="sub pace-auth-status" role="status" aria-live="polite"></p>
      <div class="pace-email-actions mt2">
        <button class="btn" type="button" onclick="paceEmailSubmit('create')">Create account</button>
        <button class="btn soft" type="button" onclick="paceEmailSubmit('sign-in')">Sign in</button>
      </div>
      <button class="pace-link mt1" type="button" onclick="paceResetPassword()">Forgot password</button>
      <button class="pace-link pace-back" type="button" onclick="closeSheets()">Back</button>
    </div>`);
    setTimeout(function () { var input = document.getElementById("paceEmail"); if (input) input.focus(); }, 0);
  }

  function paceGoogleSignIn() {
    var cfg = window.PACE_FB_CONFIG || {};
    if (!cfg.googleClientId) {
      paceAuthToast("Google sign-in is not switched on yet. Email + password works now.");
      return;
    }
    paceAuthToast("Opening Google…");
    loadProviderScript("https://accounts.google.com/gsi/client", function () {
      return !!(window.google && window.google.accounts && window.google.accounts.id);
    }).then(function () {
      window.google.accounts.id.initialize({
        client_id: cfg.googleClientId,
        callback: function (response) {
          if (!response || !response.credential) {
            paceAuthToast("Google sign-in was closed. Nothing changed.");
            return;
          }
          PACE_FB.googleSignIn(response.credential, location.origin)
            .then(function (session) { return completeSignIn(session); })
            .catch(function (error) { paceAuthToast(paceError(error)); });
        }
      });
      window.google.accounts.id.prompt(function (moment) {
        try {
          if (moment && (moment.isNotDisplayed() || moment.isSkippedMoment())) {
            paceAuthToast("Google did not answer. Nothing changed. Try again, or use email + password.");
          } else if (moment && moment.isDismissedMoment()) {
            paceAuthToast("Google sign-in was closed. Nothing changed.");
          }
        } catch (e) {}
      });
    }).catch(function () {
      paceAuthToast("Google did not load. Check your connection, or use email + password.");
    });
  }

  function paceAppleSignIn() {
    var cfg = window.PACE_FB_CONFIG || {};
    if (!cfg.appleEnabled) {
      paceAuthToast("Apple sign-in on web is coming");
      return;
    }
    if (!cfg.appleClientId) {
      paceAuthToast("Apple sign-in is not ready yet. Email + password works now.");
      return;
    }
    paceAuthToast("Opening Apple…");
    loadProviderScript("https://appleid.cdn-apple.com/appleauth/static/jsapi/appleid/1/en_US/appleid.auth.js", function () {
      return !!(window.AppleID && window.AppleID.auth);
    }).then(function () {
      window.AppleID.auth.init({
        clientId: cfg.appleClientId,
        scope: "name email",
        redirectURI: location.origin + location.pathname,
        state: "pace-door",
        usePopup: true
      });
      return window.AppleID.auth.signIn().catch(function () {
        paceAuthToast("Apple sign-in was closed. Nothing changed.");
        return null;
      });
    }).then(function (response) {
      if (!response) return;
      var userName = response.user && response.user.name;
      var name = userName && [userName.firstName, userName.lastName].filter(Boolean).join(" ");
      var idToken = response.authorization && response.authorization.id_token;
      if (!idToken) {
        paceAuthToast("Apple sign-in was closed. Nothing changed.");
        return;
      }
      if (name) {
        try { localStorage.setItem("pace-pending-name", String(name).slice(0, 60)); } catch (e) {}
      }
      return PACE_FB.appleSignIn(idToken).then(function (session) { return completeSignIn(session, name); });
    }).catch(function (error) {
      paceAuthToast(paceError(error));
    });
  }

  function paceDemo() {
    window.PaceAuth = null;
    S.name = "";
    enter(1);
  }

  function paceConfirmSignOut() {
    closeSheets();
    sheet(`<div class="pace-confirm">
      <div class="eyebrow">Account</div><h2 class="mt1">Sign out?</h2>
      <p class="sub">Your saved calendar stays with your account.</p>
      <button class="btn mt2" type="button" onclick="paceSignOutNow()">Sign out</button>
      <button class="btn soft mt1" type="button" onclick="closeSheets()">Keep using Pace</button>
    </div>`);
  }

  function paceSignOutNow() {
    closeSheets();
    if (PACE_FB.signOut) PACE_FB.signOut();
    window.PaceAuth = null;
    go("door");
  }

  function paceConfirmDelete() {
    if (!window.PaceAuth || !window.PaceAuth.uid) {
      paceAuthToast("Sign in first to delete your account.");
      return;
    }
    closeSheets();
    sheet(`<div class="pace-confirm">
      <div class="eyebrow">Account</div><h2 class="mt1">Delete your account?</h2>
      <p class="sub">This removes your saved Pace data and account. This cannot be undone.</p>
      <button class="btn pace-danger mt2" type="button" onclick="paceDeleteAccountNow()">Delete account</button>
      <button class="btn soft mt1" type="button" onclick="closeSheets()">Keep my account</button>
      <p id="paceDeleteStatus" class="sub pace-auth-status" role="status" aria-live="polite"></p>
    </div>`);
  }

  function paceDeleteAccountNow() {
    var status = document.getElementById("paceDeleteStatus");
    var uid = window.PaceAuth && window.PaceAuth.uid;
    if (!uid || !PACE_FB.fsDelete || !PACE_FB.deleteAccount) {
      if (status) status.textContent = "Account deletion is not ready yet.";
      return;
    }
    if (status) status.textContent = "Removing your account…";
    var path = "users/" + encodeURIComponent(uid) + "/data/state";
    var settle = window.PaceData && window.PaceData.syncNow ? window.PaceData.syncNow() : Promise.resolve();
    Promise.resolve(settle).then(function () { return PACE_FB.fsDelete(path); }).then(function () { return PACE_FB.deleteAccount(); })
      .then(function () {
        window.PaceAuth = null;
        closeSheets();
        go("door");
        paceAuthToast("Your account was deleted.");
      })
      .catch(function (error) {
        if (status) status.textContent = paceError(error);
      });
  }

  function paceSettings() {
    var html = originalSettings ? originalSettings() : `<div class="screen"><div class="pad"><h1>Settings</h1></div></div>`;
    html = html.replace(/<h3 class="mt2">Plan<\/h3>[\s\S]*?(?=<h3 class="mt2">Account<\/h3>)/, "");
    html = html.replace(/onclick="go\('door'\)"/g, 'onclick="paceConfirmSignOut()"');
    html = html.replace(/onclick="delAcc\(\)"/g, 'onclick="paceConfirmDelete()"');
    html = html.replace(/Delete my account/g, "Delete account");
    return html;
  }

  function paceMore() {
    closeSheets();
    var signOut = window.PaceAuth ? `<div class="li" onclick="paceConfirmSignOut()">${ic("x")}<b style="flex:1">Sign out</b>${ic("arrow")}</div>` : "";
    sheet(`<div class="eyebrow">More</div>
      <div class="li" onclick="closeSheets();go('habits')">${ic("star")}<b style="flex:1">Habits</b>${ic("arrow")}</div>
      <div class="li" onclick="closeSheets();go('settings')">${ic("gear")}<b style="flex:1">Settings</b>${ic("arrow")}</div>
      <div class="li" onclick="closeSheets();TS=0;go('tour')">${ic("play")}<b style="flex:1">Skip's tour</b>${ic("arrow")}</div>
      ${signOut}`);
  }

  window.paceEmailSubmit = paceEmailSubmit;
  window.paceResetPassword = paceResetPassword;
  window.paceOpenEmail = paceOpenEmail;
  window.paceGoogleSignIn = paceGoogleSignIn;
  window.paceAppleSignIn = paceAppleSignIn;
  window.paceDemo = paceDemo;
  window.paceConfirmSignOut = paceConfirmSignOut;
  window.paceSignOutNow = paceSignOutNow;
  window.paceConfirmDelete = paceConfirmDelete;
  window.paceDeleteAccountNow = paceDeleteAccountNow;

  SC.door = function () {
    return `<div class="screen full pace-door">
      <div class="pace-door-brand"><img src="${esc(LOGO)}" alt="Pace Calendar"><p>Your day, at your pace.</p></div>
      <div class="pace-door-mascot">${skip("point", 168)}</div>
      <div class="pace-door-actions">
        <button class="btn ink pace-provider pace-apple" type="button" onclick="paceAppleSignIn()" aria-label="Continue with Apple">
          <svg class="ico" viewBox="0 0 24 24" aria-hidden="true"><path fill="currentColor" stroke="none" d="M16.4 12.6c0-2.4 2-3.5 2-3.6a4.3 4.3 0 0 0-3.4-1.8c-1.4-.2-2.8.9-3.5.9s-1.8-.8-3-.8A4.5 4.5 0 0 0 4.7 9.6c-1.6 2.8-.4 6.9 1.2 9.2.8 1.1 1.7 2.3 2.9 2.3s1.6-.7 3-.7 1.8.7 3 .7 2-1.1 2.8-2.2a9 9 0 0 0 1.2-2.6 4 4 0 0 1-2.4-3.7zM14.2 5.8A4 4 0 0 0 15.1 3a4.1 4.1 0 0 0-2.7 1.4 3.8 3.8 0 0 0-.9 2.7 3.4 3.4 0 0 0 2.7-1.3z"/></svg>
          Continue with Apple
        </button>
        <button class="btn soft mt1 pace-provider" type="button" onclick="paceGoogleSignIn()" aria-label="Continue with Google">
          <svg class="ico" viewBox="0 0 24 24" aria-hidden="true"><path fill="#4285F4" stroke="none" d="M22 12.2c0-.7-.1-1.3-.2-1.9H12v3.6h5.6a4.8 4.8 0 0 1-2.1 3.2v2.6h3.4c2-1.8 3.1-4.5 3.1-7.5z"/><path fill="#34A853" stroke="none" d="M12 22c2.8 0 5.2-.9 6.9-2.5l-3.4-2.6c-.9.6-2.1 1-3.5 1-2.7 0-5-1.8-5.8-4.3H2.7v2.7A10 10 0 0 0 12 22z"/><path fill="#FBBC05" stroke="none" d="M6.2 13.6a6 6 0 0 1 0-3.8V7.1H2.7a10 10 0 0 0 0 9.2z"/><path fill="#EA4335" stroke="none" d="M12 6c1.5 0 2.9.5 4 1.6l3-3A10 10 0 0 0 2.7 7.1l3.5 2.7C7 7.8 9.3 6 12 6z"/></svg>
          Continue with Google
        </button>
        <button class="btn soft mt1 pace-provider" type="button" onclick="paceOpenEmail()">${ic("mail")}Use email</button>
        <button class="pace-look mt1" type="button" onclick="paceDemo()">Just looking</button>
      </div>
    </div>`;
  };

  SC.settings = paceSettings;
  window.delAcc = paceConfirmDelete;
  window.plans = function () { paceAuthToast("Pace is free. Every feature is included."); };
  window.more = paceMore;
  var originalGo = go;
  go = function (screen) {
    if (screen === "more") { paceMore(); return; }
    return originalGo(screen);
  };

  render = function () {
    originalRender();
    var tabs = document.getElementById("tabs");
    var nav = document.getElementById("webNav");
    if (!tabs || !nav) return;
    nav.innerHTML = tabs.hidden ? "" : tabs.innerHTML;
    nav.querySelectorAll("button").forEach(function (button) {
      if (button.getAttribute("aria-label") === "Add" || button.textContent.trim() === "") {
        button.setAttribute("aria-label", "Add");
        button.setAttribute("title", "Add");
        if (!button.textContent.trim()) button.insertAdjacentHTML("beforeend", "<span>Add</span>");
      }
    });
    var sidebar = document.getElementById("webSidebar");
    if (sidebar) sidebar.hidden = tabs.hidden;
    var stage = document.querySelector(".stage");
    if (stage) stage.classList.toggle("has-sidebar", !tabs.hidden);
  };

  window.PaceWebInit = function () {
    var session = PACE_FB.session && PACE_FB.session();
    if (session && session.uid) {
      acceptSession(session, true);
      return;
    }
    window.PaceAuth = null;
    if (S.name === "Ilse") S.name = "";
    render();
  };
})();

function paceEmailSubmit(action) { return window.paceEmailSubmit(action); }
function paceResetPassword() { return window.paceResetPassword(); }
function paceOpenEmail() { return window.paceOpenEmail(); }
function paceGoogleSignIn() { return window.paceGoogleSignIn(); }
function paceAppleSignIn() { return window.paceAppleSignIn(); }
function paceDemo() { return window.paceDemo(); }
function paceConfirmSignOut() { return window.paceConfirmSignOut(); }
function paceSignOutNow() { return window.paceSignOutNow(); }
function paceConfirmDelete() { return window.paceConfirmDelete(); }
function paceDeleteAccountNow() { return window.paceDeleteAccountNow(); }
