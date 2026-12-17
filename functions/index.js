/**
 * Night Owl Cloud Functions (requires the Firebase Blaze plan).
 *
 *  - pushNotification: mirrors every users/{uid}/notifications document to
 *    FCM, so matches, messages and safety alerts arrive even when the app is
 *    closed.
 *  - arrivalCheck: every 5 minutes, finds walkers whose arrival deadline has
 *    passed without "Arrived safely" (e.g. their phone died or the app was
 *    killed) and alerts their trusted circle and walk partner.
 *
 * Deploy: cd functions && npm install && firebase deploy --only functions
 */
const {onDocumentCreated} = require("firebase-functions/v2/firestore");
const {onSchedule} = require("firebase-functions/v2/scheduler");
const {logger} = require("firebase-functions");
const {initializeApp} = require("firebase-admin/app");
const {getFirestore, FieldValue, Timestamp} = require("firebase-admin/firestore");
const {getMessaging} = require("firebase-admin/messaging");

initializeApp();
const db = getFirestore();

const SAFETY_TYPES = new Set(["sos", "overdue"]);
const INVALID_TOKEN_CODES = new Set([
  "messaging/registration-token-not-registered",
  "messaging/invalid-registration-token",
]);

exports.pushNotification = onDocumentCreated(
  "users/{uid}/notifications/{notificationId}",
  async (event) => {
    const n = event.data && event.data.data();
    if (!n) return;

    // Push tokens are owner-only data in users/{uid}/private/profile.
    const userRef = db.doc(`users/${event.params.uid}/private/profile`);
    const user = await userRef.get();
    const tokens = user.get("fcmTokens") || [];
    if (tokens.length === 0) return;

    const safety = SAFETY_TYPES.has(n.type);
    const data = {type: n.type || ""};
    for (const key of ["sessionId", "requestId", "trackId"]) {
      if (n[key]) data[key] = String(n[key]);
    }

    const response = await getMessaging().sendEachForMulticast({
      tokens,
      notification: {title: n.title, body: n.body},
      data,
      android: {
        priority: "high",
        notification: {
          channelId: "night_owl_alerts",
          sound: "default",
          color: safety ? "#FF5252" : "#FFB74D",
        },
      },
      apns: {
        payload: {
          aps: {
            "sound": "default",
            "interruption-level": safety ? "time-sensitive" : "active",
          },
        },
      },
    });

    // Drop tokens of uninstalled apps.
    const stale = [];
    response.responses.forEach((r, i) => {
      if (!r.success && r.error && INVALID_TOKEN_CODES.has(r.error.code)) {
        stale.push(tokens[i]);
      }
    });
    if (stale.length > 0) {
      await userRef.update({fcmTokens: FieldValue.arrayRemove(...stale)});
    }
  },
);

exports.arrivalCheck = onSchedule("every 5 minutes", async () => {
  // Give the in-app "Are you safe?" prompt a couple of minutes to run first.
  const cutoff = Timestamp.fromMillis(Date.now() - 2 * 60 * 1000);
  const overdue = await db.collection("walk_requests")
    .where("status", "==", "active")
    .where("arrivalDeadline", "<=", cutoff)
    .get();

  for (const doc of overdue.docs) {
    const r = doc.data();
    if (r.overdueAlerted) continue;
    await doc.ref.update({overdueAlerted: true});

    const recipients = new Set();
    const contacts = await db.collection(`users/${r.uid}/contacts`).get();
    contacts.forEach((c) => {
      if (c.get("linkedUid")) recipients.add(c.get("linkedUid"));
    });
    if (r.sessionId) {
      const session = await db.doc(`walk_sessions/${r.sessionId}`).get();
      const members = session.get("members") || {};
      for (const uid of session.get("participants") || []) {
        if (uid !== r.uid && !(members[uid] && members[uid].arrived)) recipients.add(uid);
      }
    }

    if (r.trackId) {
      await db.doc(`live_tracks/${r.trackId}`)
        .update({status: "overdue", updatedAt: FieldValue.serverTimestamp()})
        .catch((e) => logger.warn("Could not flag live track", e));
    }
    await db.collection("alerts").add({
      type: "overdue",
      uid: r.uid,
      name: r.userName || "",
      sessionId: r.sessionId || null,
      trackId: r.trackId || null,
      source: "server",
      createdAt: FieldValue.serverTimestamp(),
    });

    const firstName = (r.userName || "Your contact").split(" ")[0];
    const batch = db.batch();
    for (const uid of recipients) {
      batch.set(db.collection(`users/${uid}/notifications`).doc(), {
        type: "overdue",
        title: `${firstName} has not arrived yet`,
        body: `${firstName} did not confirm arriving safely in time. Please check on them.`,
        fromUid: r.uid,
        sessionId: r.sessionId || null,
        trackId: r.trackId || null,
        read: false,
        createdAt: FieldValue.serverTimestamp(),
      });
    }
    await batch.commit();
    logger.info(`Overdue alert for ${r.uid} sent to ${recipients.size} recipient(s)`);
  }
});
