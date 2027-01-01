# 0009: Feedback is the one thing that leaves the Mac

Status: accepted · 2026-12-31 · GGS-233, GGS-236

People testing Margin need a way to say what broke, without an account and without posting in public.

1. **One exception to "nothing leaves the Mac".** Margin posts to `feedback.marginapp.studio` after someone presses Send on the feedback form, and again later only if that report couldn't be sent. No telemetry and no crash reports.
2. **The form shows everything it sends:** the kind, the message, an email address and a screenshot if they're added, and Margin's version, the macOS version, the Mac's model and whether the display has a notch. A random ID goes along so a retry isn't filed twice; it belongs to that report, not to the person. Lists and notes are never included.
3. **Reports become private Linear issues** through a small Cloudflare Worker (`services/feedback`), so no Linear key ships in the app. The Worker keeps no copy.
4. **A report that can't be sent waits on the Mac** in `Application Support/Margin/Feedback`, and Settings shows it with a Cancel button. Margin tries again when the Mac is back online, when the server said to, or at the next launch.
5. **Screenshots are redrawn as JPEG** before they're shown in the form, which makes them small enough and drops hidden details such as where a photo was taken.
