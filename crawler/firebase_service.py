"""Firebase Firestore persistence, initial seeding, and FCM topic push service."""

from __future__ import annotations

import base64
import json
import logging
import os
from dataclasses import dataclass
from typing import Any

import firebase_admin
from firebase_admin import credentials, firestore, messaging
from google.cloud.firestore_v1.base_query import FieldFilter

from config import FIRESTORE_COLLECTION, NoticeSourceConfig
from parser import ParsedNotice

logger = logging.getLogger(__name__)

ANDROID_NOTIFICATION_CHANNEL_ID = "pnu_notice_high_importance"


@dataclass(frozen=True)
class SyncSummary:
    """Result summary for a single source synchronization run."""

    source_id: str
    seeded: bool
    saved_count: int
    pushed_notice_count: int
    pushed_message_count: int


def _parse_service_account_env(raw_value: str) -> dict[str, Any]:
    """Parse service account JSON from plain JSON text or base64-encoded JSON."""
    stripped = raw_value.strip()
    if stripped.startswith("{"):
        return json.loads(stripped)

    decoded = base64.b64decode(stripped).decode("utf-8")
    return json.loads(decoded)


def init_firebase_app(service_account_path: str | None = None) -> firebase_admin.App:
    """Initialize Firebase Admin SDK using GitHub Secrets env var or key file."""
    if firebase_admin._apps:
        return firebase_admin.get_app()

    env_json = os.environ.get("FIREBASE_SERVICE_ACCOUNT_JSON", "").strip()
    if env_json:
        cred_dict = _parse_service_account_env(env_json)
        cred = credentials.Certificate(cred_dict)
        return firebase_admin.initialize_app(cred)

    key_path = service_account_path or os.environ.get(
        "GOOGLE_APPLICATION_CREDENTIALS", ""
    ).strip()
    if key_path:
        if not os.path.isfile(key_path):
            raise FileNotFoundError(f"Service account file not found: {key_path}")
        cred = credentials.Certificate(key_path)
        return firebase_admin.initialize_app(cred)

    raise RuntimeError(
        "Firebase 인증 정보를 찾을 수 없습니다. "
        "환경변수 FIREBASE_SERVICE_ACCOUNT_JSON을 설정하거나 "
        "로컬 파싱 테스트 시 --dry-run 옵션을 사용하세요."
    )


def _is_source_empty(db: firestore.Client, source_id: str) -> bool:
    """Return True if Firestore `notices` has zero documents for `source_id`."""
    query = (
        db.collection(FIRESTORE_COLLECTION)
        .where(filter=FieldFilter("source", "==", source_id))
        .limit(1)
    )
    docs = list(query.stream())
    return len(docs) == 0


def _seed_initial_notices(
    db: firestore.Client,
    notices: list[ParsedNotice],
    source_config: NoticeSourceConfig,
) -> int:
    """Store up to `seed_limit` (10) latest notices without sending push notifications."""
    seed_items = notices[: source_config.seed_limit]
    if not seed_items:
        return 0

    batch = db.batch()
    collection_ref = db.collection(FIRESTORE_COLLECTION)

    for notice in seed_items:
        doc_ref = collection_ref.document(notice.doc_id)
        payload = notice.to_firestore_dict(seeded=True)
        payload["crawled_at"] = firestore.SERVER_TIMESTAMP
        batch.set(doc_ref, payload, merge=True)

    batch.commit()
    logger.info(
        "[SEED] '%s' 초기 데이터 %d건을 Firestore에 시드 저장했습니다 (푸시 미발송).",
        source_config.source_id,
        len(seed_items),
    )
    return len(seed_items)


def _send_notice_push_to_topics(
    notice: ParsedNotice,
    source_config: NoticeSourceConfig,
) -> int:
    """Send FCM notifications to `pnu_bio_all` and any matched keyword topics."""
    collapse_id = f"notice_{notice.doc_id}"
    notification_title = f"[{source_config.short_name}] 새 공지사항"
    data_payload = notice.to_fcm_data_payload()
    sent_messages = 0

    for topic in notice.topics:
        message = messaging.Message(
            topic=topic,
            notification=messaging.Notification(
                title=notification_title,
                body=notice.title,
            ),
            data=data_payload,
            android=messaging.AndroidConfig(
                priority="high",
                collapse_key=collapse_id,
                notification=messaging.AndroidNotification(
                    channel_id=ANDROID_NOTIFICATION_CHANNEL_ID,
                    tag=collapse_id,
                    click_action="FLUTTER_NOTIFICATION_CLICK",
                ),
            ),
            apns=messaging.APNSConfig(
                headers={
                    "apns-priority": "10",
                    "apns-collapse-id": collapse_id,
                },
                payload=messaging.APNSPayload(
                    aps=messaging.Aps(
                        sound="default",
                        content_available=True,
                    ),
                ),
            ),
        )
        message_id = messaging.send(message)
        sent_messages += 1
        logger.info(
            "[FCM] 발송 완료 | id=%s | topic=%s | msg_id=%s | title=%s",
            notice.id,
            topic,
            message_id,
            notice.title,
        )

    return sent_messages


def sync_source_notices(
    notices: list[ParsedNotice],
    source_config: NoticeSourceConfig,
    *,
    send_push: bool = True,
) -> SyncSummary:
    """Persist new notices to Firestore and trigger FCM topic notifications."""
    db = firestore.client()
    collection_ref = db.collection(FIRESTORE_COLLECTION)

    # 1. 최초 실행(해당 source 문서가 0건인 상태): 최신 10건만 시드 저장하고 푸시 생략
    if _is_source_empty(db, source_config.source_id):
        saved = _seed_initial_notices(db, notices, source_config)
        return SyncSummary(
            source_id=source_config.source_id,
            seeded=True,
            saved_count=saved,
            pushed_notice_count=0,
            pushed_message_count=0,
        )

    if not notices:
        return SyncSummary(
            source_id=source_config.source_id,
            seeded=False,
            saved_count=0,
            pushed_notice_count=0,
            pushed_message_count=0,
        )

    # 2. 단일 배치 조회(get_all)로 이미 저장된 게시글 ID 확인 (중복 저장·알림 원천 차단)
    doc_refs = [collection_ref.document(n.doc_id) for n in notices]
    snapshots = db.get_all(doc_refs)
    existing_ids = {snap.id for snap in snapshots if snap.exists}

    new_notices = [n for n in notices if n.doc_id not in existing_ids]
    if not new_notices:
        logger.info("[%s] 신규 공지사항이 없습니다.", source_config.source_id)
        return SyncSummary(
            source_id=source_config.source_id,
            seeded=False,
            saved_count=0,
            pushed_notice_count=0,
            pushed_message_count=0,
        )

    saved_count = 0
    pushed_notice_count = 0
    pushed_message_count = 0

    # 오래된 신규 글부터 순서대로 저장 및 발송하여 최신 글이 알림창 최상단에 위치하도록 처리
    for notice in reversed(new_notices):
        doc_ref = collection_ref.document(notice.doc_id)
        payload = notice.to_firestore_dict(seeded=False)
        payload["crawled_at"] = firestore.SERVER_TIMESTAMP
        doc_ref.set(payload, merge=True)
        saved_count += 1

        if send_push:
            sent = _send_notice_push_to_topics(notice, source_config)
            pushed_notice_count += 1
            pushed_message_count += sent

    return SyncSummary(
        source_id=source_config.source_id,
        seeded=False,
        saved_count=saved_count,
        pushed_notice_count=pushed_notice_count,
        pushed_message_count=pushed_message_count,
    )
