# Security policy

flutchat is an unofficial Rocket.Chat client in development; there are no released builds yet.
Security fixes go into the main branch.

## Reporting a vulnerability

Please report vulnerabilities **privately** through GitHub's private vulnerability reporting:
open the repository's **Security** tab and choose **Report a vulnerability**
([GitHub documentation](https://docs.github.com/en/code-security/security-advisories/guidance-on-reporting-and-writing-information-about-vulnerabilities/privately-reporting-a-security-vulnerability)).
Do not open a public issue, pull request or discussion for a vulnerability.

A useful report says:

- what an attacker can do and what they need (a malicious server, a malicious message or file,
  access to the device, another app on the same phone…);
- the app version or commit, platform and Rocket.Chat server version;
- steps to reproduce, ideally with a minimal message, file or server response;
- whether you plan to publish your findings, and when.

Please do not include real tokens, passwords or other people's messages; replace them with
made-up values.

## What to expect

This is a small volunteer project, so there is no guaranteed response time. We aim to confirm
the report, agree on the severity and a fix with you, and credit you in the advisory if you wish.
<!-- Owner: fill in response times you can commit to, if any. -->

## Scope

In scope: the code in this repository (the app and the packages in `packages/`), its platform
projects and build scripts.

Out of scope, please report elsewhere:

- vulnerabilities in the Rocket.Chat **server** or the official Rocket.Chat apps: report them to
  Rocket.Chat directly (see their security policy);
- vulnerabilities in third-party packages or libraries (Flutter, media_kit/libmpv, FFmpeg,
  BoringSSL, WebKitGTK…): report them upstream; tell us too if flutchat is affected in a special
  way;
- the test server setup in `docker/rocketchat`, which is meant only for local testing (no rate
  limits, weak defaults).

Some known limitations are documented and not vulnerabilities by themselves: the on-device
database is not encrypted, and there are no push notifications (see the README). Reports showing
that they are worse than described are welcome.
