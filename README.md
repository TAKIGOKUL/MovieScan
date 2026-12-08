# Interval

Snack ordering from a cinema seat. One Android app for customers, kitchen, delivery staff and the manager.

## Try it on one phone
Install the APK. It starts with a demo theater stored on that phone. Choose "Type seat number", enter F5 and order.
Then open "Staff sign in": kitchen 1111, delivery 2222, manager 9999.

## Share orders between phones
    dart run bin/server.dart 8080 theater.json
It prints the staff PINs once (first run) and the address. In the app: Staff sign in, Connect to a server.
Print seat codes after connecting. They contain the server's address, so customers connect by scanning.
Give the server a fixed address first, or printed codes stop working when it changes.

## Before real money
- Payments are a test. `_pay` in `lib/core/theater.dart` trusts the phone. Replace it with a gateway order
  and a signed webhook, using the theater's own merchant account.
- Run the server behind HTTPS and remove `usesCleartextTraffic` from the Android manifest.
- Verify phone numbers with an OTP before birthday offers are worth real money.
- Sign the release build with your own key. It uses the debug key now.
- `theater.json` holds PINs and customer birthdays. Keep it private and backed up.

## Code
- `lib/core` rules, prices, offers, permissions. Shared by the app and the server.
- `lib/app_state.dart` connection, cart, sign-in.
- `lib/ui` screens.
- `flutter test` runs the rules and the full order flow on phone, large-text and tablet sizes.
  Set `SHOTS=/some/folder` to save pictures of each step.
