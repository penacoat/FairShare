# FairShare
digital automated chore chart for multi-person households

Hello Brooklyn

you can change whatever

dont be a brinch, push from a branch !

## What it does
- Email accounts; start a household or join one with an invite code
- Add housemates who don't have the app, by name
- Chores rotate daily, weekly, every 2 weeks or monthly
- Tick chores off and hand one to someone else
- Household reminders for chores not ticked off by a chosen day and time

## One-time Firebase setup
1. Firebase console > Authentication > Sign-in method: enable **Email/Password**.
2. Publish the security rules (this replaces the rules now in the project):
   `firebase deploy --only firestore:rules --project fairshare6767`
   (or paste `firestore.rules` into Firestore > Rules in the console).

## Run
    flutter pub get
    flutter run

If CocoaPods complains about versions: `cd ios && pod update`.

## Android (not set up yet)
1. `flutter create --platforms=android .`
2. `flutterfire configure`
3. Follow the Android setup for
   [flutter_local_notifications](https://pub.dev/packages/flutter_local_notifications#-android-setup)
   (desugaring, permissions and receivers for scheduled notifications).

## Code map
- `lib/models/household.dart` rotation and fairness rules (no Flutter imports)
- `lib/models/reminder_plan.dart` which reminders to schedule
- `lib/services/` Firestore and notifications
- `lib/screens/` UI

## Tests
    flutter test
