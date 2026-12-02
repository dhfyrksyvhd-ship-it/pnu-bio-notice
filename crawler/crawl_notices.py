#!/usr/bin/env python3
"""CLI entrypoint for notice crawling, Firestore syncing, and FCM push dispatch."""

from __future__ import annotations

import argparse
import json
import logging
import sys

import requests

from config import DEFAULT_SOURCE_ID, NOTICE_SOURCES, NoticeSourceConfig
from parser import ParseReport, collect_notices_for_source


def _configure_console_utf8() -> None:
    """Ensure Korean text renders cleanly in Windows PowerShell / CI logs."""
    for stream in (sys.stdout, sys.stderr):
        reconfigure = getattr(stream, "reconfigure", None)
        if callable(reconfigure):
            reconfigure(encoding="utf-8")


def is_transient_network_error(exc: BaseException) -> bool:
    """Return True if `exc` is a transient external site/network error (`[WARN]`, exit 0).

    Covers `Timeout`, `ConnectionError`, `RetryError`, `ChunkedEncodingError`,
    and HTTP 5xx / 408 / 429 / temporary upstream errors.
    """
    if isinstance(
        exc,
        (
            requests.Timeout,
            requests.ConnectionError,
            requests.exceptions.RetryError,
            requests.exceptions.ChunkedEncodingError,
        ),
    ):
        return True

    if isinstance(exc, requests.HTTPError):
        resp = exc.response
        if resp is None:
            return True
        status = resp.status_code
        if status >= 500 or status in (403, 408, 429):
            return True

    if isinstance(exc, requests.RequestException):
        return True

    return False


def _print_dry_run_report(
    source_config: NoticeSourceConfig,
    report: ParseReport,
    *,
    as_json: bool = False,
) -> None:
    """Display human-readable or JSON verification report during `--dry-run`."""
    seed_count = min(len(report.notices), source_config.seed_limit)

    if as_json:
        output = {
            "source": source_config.source_id,
            "provider": source_config.provider,
            "display_name": source_config.display_name,
            "target_url": source_config.list_url,
            "stats": {
                "total_rows": report.total_rows,
                "skipped_header_rows": report.skipped_header_rows,
                "skipped_pinned_rows": report.skipped_pinned_rows,
                "skipped_invalid_rows": report.skipped_invalid_rows,
                "extracted_notices": len(report.notices),
                "initial_seed_count": seed_count,
                "summary_note": report.summary_note,
            },
            "notices": [n.to_dict() for n in report.notices],
        }
        print(json.dumps(output, ensure_ascii=False, indent=2))
        return

    print("=" * 88)
    print(
        f"[DRY-RUN] {source_config.display_name} "
        f"(source={source_config.source_id}, provider={source_config.provider})"
    )
    print(f"대상 URL : {source_config.list_url}")
    print("-" * 88)
    if report.summary_note:
        print(f"게시판별 현황: {report.summary_note}")
        print(
            f"총 조회 피드: {report.total_rows}개 | "
            f"선별된 게시글(feedId 내림차순): {len(report.notices)}개"
        )
    else:
        print(
            f"전체 테이블 행: {report.total_rows}개 | "
            f"헤더(<th>) 제외: {report.skipped_header_rows}개 | "
            f"상단 '일반공지' 제외: {report.skipped_pinned_rows}개 | "
            f"추출된 일반 게시글: {len(report.notices)}개"
        )
    print(f"최초 실행 시 시드(Seed) 저장 대상: 최신 {seed_count}건 (푸시 미발송)")
    print("=" * 88)

    for idx, notice in enumerate(report.notices, start=1):
        attach_badge = " [첨부]" if notice.has_attachment else ""
        kw_str = ", ".join(notice.keywords) if notice.keywords else "없음"
        topics_str = ", ".join(notice.topics)
        seed_marker = (
            f"[SEED {source_config.seed_limit}]"
            if idx <= source_config.seed_limit
            else "[SKIP ON SEED]"
        )
        print(
            f"{idx:02d}. {seed_marker} DOC_ID={notice.doc_id} (ID={notice.id}) | "
            f"{notice.date} | {notice.author}{attach_badge}"
        )
        print(f"    제목   : {notice.title}")
        print(f"    URL    : {notice.url}")
        print(f"    분류/키워드: {kw_str} -> 발송 토픽: [{topics_str}]")

    if report.notices:
        sample = report.notices[0]
        print("-" * 88)
        print("[샘플 FCM data 페이로드 (최신 1번 게시글 기준)]")
        print(json.dumps(sample.to_fcm_data_payload(), ensure_ascii=False, indent=2))
    print("=" * 88)


def _resolve_target_sources(source_arg: str) -> list[NoticeSourceConfig]:
    cleaned = source_arg.strip()
    if cleaned == "all":
        return list(NOTICE_SOURCES.values())

    requested_ids = [part.strip() for part in cleaned.split(",") if part.strip()]
    if not requested_ids:
        raise ValueError("최소 1개 이상의 source ID를 지정해야 합니다.")

    available = ", ".join(sorted(NOTICE_SOURCES.keys()))
    resolved: list[NoticeSourceConfig] = []
    for sid in requested_ids:
        if sid not in NOTICE_SOURCES:
            raise ValueError(
                f"알 수 없는 source '{sid}' 입니다. 사용 가능한 값: {available}, all"
            )
        resolved.append(NOTICE_SOURCES[sid])
    return resolved


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="공지사항/라운지 수집 및 Firebase Firestore/FCM 연동 스크립트"
    )
    parser.add_argument(
        "--source",
        default=DEFAULT_SOURCE_ID,
        help=f"수집할 채널 ID (기본값: {DEFAULT_SOURCE_ID}, 전체 실행: all)",
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="Firebase 연결 없이 실제 페이지/API 수집 및 파싱 결과만 출력합니다.",
    )
    parser.add_argument(
        "--no-push",
        action="store_true",
        help="Firestore에는 저장하되 FCM 푸시 알림 발송만 생략합니다.",
    )
    parser.add_argument(
        "--service-account",
        default=None,
        help="로컬 테스트용 Firebase 서비스 계정 JSON 파일 경로 (선택)",
    )
    parser.add_argument(
        "--html-file",
        default=None,
        help="네트워크 요청 대신 지정한 로컬 HTML 파일을 파싱합니다 (선택)",
    )
    parser.add_argument(
        "--json",
        action="store_true",
        help="--dry-run 결과를 JSON 포맷으로 출력합니다.",
    )
    return parser.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    _configure_console_utf8()
    logging.addLevelName(logging.WARNING, "WARN")
    logging.basicConfig(
        level=logging.INFO,
        format="%(asctime)s [%(levelname)s] %(message)s",
        datefmt="%Y-%m-%d %H:%M:%S",
    )

    args = parse_args(argv)
    target_sources = _resolve_target_sources(args.source)

    # Firebase 인증 초기화 실패는 치명적 설정 오류이므로 즉시 예외 발생(종료 코드 1)
    if not args.dry_run:
        from firebase_service import init_firebase_app, sync_source_notices

        init_firebase_app(args.service_account)

    succeeded_sources: list[str] = []
    transient_skipped_sources: list[str] = []
    fatal_failed_sources: list[str] = []

    for source_config in target_sources:
        sid = source_config.source_id
        logging.info(
            "[%s] 데이터 수집 시작 (%s): %s",
            sid,
            source_config.provider,
            source_config.list_url,
        )

        try:
            report = collect_notices_for_source(
                source_config,
                html_file=args.html_file,
            )
            if not report.notices:
                logging.warning(
                    "[%s] 추출된 게시글이 0건입니다(일시 점검 또는 빈 응답 가능성). 다음 채널로 계속 진행합니다.",
                    sid,
                )
                transient_skipped_sources.append(sid)
                continue

            if args.dry_run:
                _print_dry_run_report(source_config, report, as_json=args.json)
                succeeded_sources.append(sid)
                continue

            summary = sync_source_notices(
                report.notices,
                source_config,
                send_push=not args.no_push,
            )
            logging.info(
                "[%s] 동기화 완료 | 시드모드=%s | 저장=%d건 | 푸시공지=%d건 | 발송메시지=%d건",
                summary.source_id,
                summary.seeded,
                summary.saved_count,
                summary.pushed_notice_count,
                summary.pushed_message_count,
            )
            succeeded_sources.append(sid)

        except Exception as exc:
            if is_transient_network_error(exc):
                logging.warning(
                    "[%s] 일시적 네트워크/대상 서버 지연 발생 (나머지 채널 계속 수집, 정상 종료 처리): %s",
                    sid,
                    exc,
                )
                transient_skipped_sources.append(sid)
            else:
                logging.exception(
                    "[%s] 치명적 오류 발생 (나머지 채널은 계속 시도합니다): %s",
                    sid,
                    exc,
                )
                fatal_failed_sources.append(sid)

    logging.info(
        "전체 실행 요약 | 성공=%s | 일시지연건너뜀=%s | 치명적오류=%s",
        succeeded_sources or "없음",
        transient_skipped_sources or "없음",
        fatal_failed_sources or "없음",
    )

    # 코드 버그나 Firebase 권한/인증 오류 등 치명적 예외가 있었을 때만 1을 반환
    if fatal_failed_sources:
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
