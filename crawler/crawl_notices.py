#!/usr/bin/env python3
"""CLI entrypoint for PNU notice crawling, Firestore syncing, and FCM push dispatch."""

from __future__ import annotations

import argparse
import json
import logging
import pathlib
import sys

from config import DEFAULT_SOURCE_ID, NOTICE_SOURCES, NoticeSourceConfig
from parser import ParseReport, fetch_board_html, parse_notices_with_report


def _configure_console_utf8() -> None:
    """Ensure Korean text renders cleanly in Windows PowerShell / CI logs."""
    for stream in (sys.stdout, sys.stderr):
        reconfigure = getattr(stream, "reconfigure", None)
        if callable(reconfigure):
            reconfigure(encoding="utf-8")


def _print_dry_run_report(
    source_config: NoticeSourceConfig,
    report: ParseReport,
    *,
    as_json: bool = False,
) -> None:
    """Display human-readable or JSON verification report during `--dry-run`."""
    if as_json:
        output = {
            "source": source_config.source_id,
            "display_name": source_config.display_name,
            "target_url": source_config.list_url,
            "stats": {
                "total_rows": report.total_rows,
                "skipped_header_rows": report.skipped_header_rows,
                "skipped_pinned_rows": report.skipped_pinned_rows,
                "skipped_invalid_rows": report.skipped_invalid_rows,
                "extracted_general_notices": len(report.notices),
                "initial_seed_count": min(len(report.notices), source_config.seed_limit),
            },
            "notices": [n.to_dict() for n in report.notices],
        }
        print(json.dumps(output, ensure_ascii=False, indent=2))
        return

    print("=" * 84)
    print(f"[DRY-RUN] {source_config.display_name} ({source_config.source_id})")
    print(f"대상 URL : {source_config.list_url}")
    print("-" * 84)
    print(
        f"전체 테이블 행: {report.total_rows}개 | "
        f"헤더(<th>) 제외: {report.skipped_header_rows}개 | "
        f"상단 '일반공지' 제외: {report.skipped_pinned_rows}개 | "
        f"추출된 일반 게시글: {len(report.notices)}개"
    )
    print(
        f"최초 실행 시 시드(Seed) 저장 대상: 최신 {min(len(report.notices), source_config.seed_limit)}건 (푸시 미발송)"
    )
    print("=" * 84)

    for idx, notice in enumerate(report.notices, start=1):
        attach_badge = " [첨부]" if notice.has_attachment else ""
        kw_str = ", ".join(notice.keywords) if notice.keywords else "없음"
        topics_str = ", ".join(notice.topics)
        seed_marker = (
            "[SEED 10]" if idx <= source_config.seed_limit else "[SKIP ON SEED]"
        )
        print(
            f"{idx:02d}. {seed_marker} ID={notice.id} | {notice.date} | {notice.author}{attach_badge}"
        )
        print(f"    제목   : {notice.title}")
        print(f"    URL    : {notice.url}")
        print(f"    키워드 : {kw_str} -> 발송 토픽: [{topics_str}]")

    if report.notices:
        sample = report.notices[0]
        print("-" * 84)
        print("[샘플 FCM data 페이로드 (최신 1번 공지 기준)]")
        print(json.dumps(sample.to_fcm_data_payload(), ensure_ascii=False, indent=2))
    print("=" * 84)


def _resolve_target_sources(source_arg: str) -> list[NoticeSourceConfig]:
    if source_arg == "all":
        return list(NOTICE_SOURCES.values())
    if source_arg not in NOTICE_SOURCES:
        available = ", ".join(sorted(NOTICE_SOURCES.keys()))
        raise ValueError(
            f"알 수 없는 source '{source_arg}' 입니다. 사용 가능한 값: {available}, all"
        )
    return [NOTICE_SOURCES[source_arg]]


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="부산대학교 학부공지사항 수집 및 Firebase Firestore/FCM 연동 스크립트"
    )
    parser.add_argument(
        "--source",
        default=DEFAULT_SOURCE_ID,
        help=f"수집할 게시판 ID (기본값: {DEFAULT_SOURCE_ID}, 전체 실행: all)",
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="Firebase 연결 없이 실제 웹페이지 수집 및 파싱 결과만 출력합니다.",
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
    logging.basicConfig(
        level=logging.INFO,
        format="%(asctime)s [%(levelname)s] %(message)s",
        datefmt="%Y-%m-%d %H:%M:%S",
    )

    args = parse_args(argv)
    target_sources = _resolve_target_sources(args.source)

    if not args.dry_run:
        from firebase_service import init_firebase_app, sync_source_notices

        init_firebase_app(args.service_account)

    for source_config in target_sources:
        if args.html_file:
            html = pathlib.Path(args.html_file).read_text(encoding="utf-8")
        else:
            logging.info(
                "[%s] 게시판 페이지 요청 중: %s",
                source_config.source_id,
                source_config.list_url,
            )
            html = fetch_board_html(source_config.list_url)

        report = parse_notices_with_report(html, source_config)
        if not report.notices:
            logging.error(
                "[%s] 추출된 일반 공지사항이 0건입니다. 게시판 구조를 확인해주세요.",
                source_config.source_id,
            )
            return 1

        if args.dry_run:
            _print_dry_run_report(source_config, report, as_json=args.json)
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

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
