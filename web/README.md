# Pace web
Source in web/src (mockup v8 layers + pace-sync.js data/auth bridge + pace-web.js responsive shell). Build: `python3 web/build.py` -> web/dist. Deploy: `cd web/dist && vercel deploy --prod --name pace-web`.
Live: https://pace.ilseplacencia.shop (Vercel project pace-web). Data: Firestore users/{uid}/data/state (same doc as the iPhone app). Tests: `node web/test/sync.test.js`.
