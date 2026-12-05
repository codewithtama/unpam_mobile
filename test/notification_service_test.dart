import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unpam_mobile/core/services/notification_service.dart';

void main() {
  group('NotificationService heads-up & channel config', () {
    test('uses bumped Android channel IDs to bypass stale OS channel cache', () {
      expect(NotificationService.forumReplyChannelId, 'the_pams_forum_reply_v3');
      expect(
        NotificationService.deadlineChannelId,
        'the_pams_deadline_reminder_v2',
      );
      expect(
        NotificationService.aiKeyReminderChannelId,
        'the_pams_ai_key_reminder_v2',
      );
    });

    test('nextTestNotificationId generates unique IDs in expected range', () {
      final idA = NotificationService.nextTestNotificationId(nowMillis: 1000001);
      final idB = NotificationService.nextTestNotificationId(nowMillis: 1000002);
      expect(idA, inInclusiveRange(3900, 4799));
      expect(idB, inInclusiveRange(3900, 4799));
      expect(idA, isNot(equals(idB)));
    });

    test('isChannelHeadsUpEligibleFromList checks high/max importance', () {
      const highChannel = AndroidNotificationChannel(
        NotificationService.forumReplyChannelId,
        'Balasan Forum Diskusi',
        importance: Importance.max,
      );
      const downgradedChannel = AndroidNotificationChannel(
        NotificationService.forumReplyChannelId,
        'Balasan Forum Diskusi',
        importance: Importance.defaultImportance,
      );

      expect(
        NotificationService.isChannelHeadsUpEligibleFromList(
          [highChannel],
          NotificationService.forumReplyChannelId,
        ),
        isTrue,
      );
      expect(
        NotificationService.isChannelHeadsUpEligibleFromList(
          [downgradedChannel],
          NotificationService.forumReplyChannelId,
        ),
        isFalse,
      );
      expect(
        NotificationService.isChannelHeadsUpEligibleFromList(
          null,
          NotificationService.forumReplyChannelId,
        ),
        isTrue,
      );
    });
  });
}
