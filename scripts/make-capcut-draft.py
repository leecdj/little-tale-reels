#!/usr/bin/env python3
"""CapCut 프로젝트를 직접 써서 «열면 소리 트랙이 이미 깔려 있게» 만든다.

🔴 왜 생겼나 (2026-08-27 사용자 지시): *「캡컷에 업로드해서 내가 그 음성을 들어보고,
   싫은 것만 내가 교체를 하는 거지.」* 스템 파일만 주면 트랙 20개를 손으로 끌어다
   자리까지 맞춰야 한다. 우리가 다 깔아 두면 사람은 **듣고 지우고 바꾸기만** 하면 된다.

🔴 **CapCut 은 공개 API 가 없다** (2026-08-27 웹 확인 · 「Open Platform」은 에디터 안에서
   도는 플러그인용이고 서버 사이드 엔드포인트가 없다). 그래서 이건 **로컬 드래프트 폴더
   포맷**을 쓰는 것이고, 그 포맷은 비공식이며 버전마다 달라진다. CapCut **9.3.0 (macOS)**
   에서 확인한 구조에 기댄다.

🔴 왜 «새로 쓰지» 않고 «복제»하나: `draft_info.json` 세그먼트 하나에 필드가 50개가 넘고
   대부분 문서가 없다. 추측해서 채우면 CapCut 이 **에러 없이 빈 프로젝트**를 연다 —
   이 레포가 제일 싫어하는 실패 방식이다. 그래서 이 기계에서 **실제로 열리는** 프로젝트를
   통째로 복사한 뒤 아는 필드(경로·길이·자리)만 갈아끼운다. 모르는 필드는 그대로 둔다.

🔴 원안은 2026-08-27 「충전 완료」 편이 편 폴더 안에 만든 것이다 (다른 세션).
   여기서는 컷을 하드코딩하지 않고 **폴더에서 읽도록** 옮겼다.

🔴 **영상은 컷별로 깐다** (2026-08-27 사용자 지적: *「영상이 컷별로 따로 되어 있는 게 아니라
   전부 다 붙여져서 있는데, 이렇게 되면 내가 수정을 못하니까」*). 완성본 한 덩어리로 깔면
   CapCut 에서 컷 하나를 못 바꾼다 — 손으로 잘라야 하고, 자른 자리는 우리가 잰 자리와
   미세하게 어긋난다. `clips/cutN.cut.mp4`(이미 컷 자리에 맞춰 잘라 둔 것)를 그대로
   세그먼트로 놓으면 **경계가 우리가 정한 그 프레임**이다.
   🔴 자리는 `cuts.json` 의 계획값이 아니라 **파일에서 실제로 잰 길이**로 쌓는다 —
   프레임 반올림 때문에 계획값으로 쌓으면 컷마다 몇 ms 씩 틈이나 겹침이 생긴다.

   소리 스템에는 지연이 이미 구워져 있어 **전부 0초**에 둔다.

되돌리기: 만들어진 프로젝트 폴더를 지우면 끝이다 (원본 파일은 안 건드린다).

사용법:
  python3 scripts/make-capcut-draft.py output/drafts/<슬러그>
  python3 scripts/make-capcut-draft.py output/drafts/<슬러그> --name 여권사진 --template 0827
  python3 scripts/make-capcut-draft.py output/drafts/<슬러그> --single   # 완성본 한 덩어리로
"""
import argparse
import copy
import glob
import json
import os
import shutil
import subprocess
import sys
import uuid

US = 1_000_000                      # CapCut 타임라인 단위 = 마이크로초
DRAFT_ROOT = os.path.expanduser("~/Movies/CapCut/User Data/Projects/com.lveditor.draft")


def uid():
    return str(uuid.uuid4()).upper()


def dur_of(path):
    out = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration",
                          "-of", "csv=p=0", path], capture_output=True, text=True).stdout.strip()
    return float(out) if out else 0.0


def pick_template(name=None):
    """`draft_info.json.bak` 이 있는 프로젝트 = «이 기계에서 열린 적이 있는» 것."""
    if name:
        p = os.path.join(DRAFT_ROOT, name)
        if not os.path.exists(os.path.join(p, "draft_info.json.bak")):
            sys.exit("❌ 템플릿에 draft_info.json.bak 이 없습니다: %s" % p)
        return p
    best = None
    for p in sorted(glob.glob(os.path.join(DRAFT_ROOT, "*"))):
        if os.path.exists(os.path.join(p, "draft_info.json.bak")):
            try:
                d = json.load(open(os.path.join(p, "draft_info.json.bak"), encoding="utf-8"))
            except Exception:
                continue
            # 세로(9:16)이고 영상·소리 트랙이 둘 다 있는 것을 고른다 — 원형이 다 필요하다
            cc = d.get("canvas_config") or {}
            types = {t["type"] for t in d.get("tracks", [])}
            if cc.get("width") == 1080 and cc.get("height") == 1920 and {"video", "audio"} <= types:
                best = p
    if not best:
        sys.exit("❌ 쓸 만한 템플릿 프로젝트가 없습니다.\n"
                 "   CapCut 에서 세로 프로젝트를 하나 만들어 영상 1개 + 소리 1개를 얹고,\n"
                 "   저장한 뒤 닫으면 draft_info.json.bak 이 생깁니다.")
    return best


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("folder")
    ap.add_argument("--name")
    ap.add_argument("--template")
    ap.add_argument("--video", default="reel.mp4",
                    help="--single 일 때 영상 트랙에 얹을 파일 (기본 무음본)")
    ap.add_argument("--single", action="store_true",
                    help="컷별로 안 나누고 완성본 한 덩어리로 깐다")
    a = ap.parse_args()

    folder = os.path.abspath(a.folder)
    cuts = json.load(open(os.path.join(folder, "cuts.json"), encoding="utf-8"))
    name = a.name or cuts.get("title") or os.path.basename(folder)
    video = os.path.join(folder, a.video)
    if not os.path.exists(video):
        sys.exit("❌ 영상이 없습니다: %s" % video)
    stems = sorted(glob.glob(os.path.join(folder, "capcut", "3-소리", "*.wav")),
                   key=lambda p: int(os.path.basename(p).split("_")[0]))
    if not stems:
        sys.exit("❌ 소리 스템이 없습니다 — 먼저 gen-silent-audio.py 를 도세요")

    tpl_dir = pick_template(a.template)
    tpl = json.load(open(os.path.join(tpl_dir, "draft_info.json.bak"), encoding="utf-8"))
    t_vid_mat = (tpl["materials"]["videos"] or [None])[0]
    t_aud_mat = (tpl["materials"]["audios"] or [None])[0]
    t_vid_seg = next(t["segments"][0] for t in tpl["tracks"] if t["type"] == "video")
    t_aud_seg = next(t["segments"][0] for t in tpl["tracks"] if t["type"] == "audio")
    if not (t_vid_mat and t_aud_mat):
        sys.exit("❌ 템플릿에 영상·소리 원형이 둘 다 있어야 합니다: %s" % tpl_dir)
    aux_of = {}
    for key in ("speeds", "placeholder_infos", "canvases",
                "sound_channel_mappings", "material_colors", "vocal_separations"):
        v = tpl["materials"].get(key) or []
        if v:
            aux_of[key] = v[0]

    out_dir = os.path.join(DRAFT_ROOT, name)
    if os.path.exists(out_dir):
        shutil.rmtree(out_dir)
    shutil.copytree(tpl_dir, out_dir)
    for junk in ("draft_info.json.bak", "draft_cover.jpg"):
        p = os.path.join(out_dir, junk)
        if os.path.exists(p):
            os.remove(p)

    # 🔴 미디어를 프로젝트 안으로 복사한다. CapCut 은 절대경로를 저장하므로
    #    워크트리가 사라지면 프로젝트가 «미디어 없음»이 된다.
    media_dir = os.path.join(out_dir, "Resources", "media")
    os.makedirs(media_dir, exist_ok=True)

    def bring(src):
        dst = os.path.join(media_dir, os.path.basename(src))
        shutil.copy2(src, dst)
        return dst

    # ── 영상 세그먼트 목록 ──────────────────────────────────────
    #    기본은 «컷별». 컷 파일이 하나도 없으면 한 덩어리로 떨어진다.
    vids = []            # (파일경로, 타임라인 시작초, 길이초)
    if not a.single:
        vdir = os.path.join(folder, "capcut", "1-영상")
        if os.path.isdir(vdir):
            shutil.rmtree(vdir)          # 옛 번호가 남으면 CapCut 이 유령 컷을 문다
        os.makedirs(vdir, exist_ok=True)
        at = 0.0
        for c in cuts["cuts"]:
            src = os.path.join(folder, "clips", "cut%d.cut.mp4" % c["n"])
            if not os.path.exists(src):
                vids = []
                print("  ⚠️  컷 파일이 없어 한 덩어리로 깝니다: %s" % os.path.basename(src))
                break
            length = dur_of(src)
            beat = "".join(ch for ch in (c.get("beat") or "") if ch not in '/\\:*?"<>|«»—·').strip()
            beat = beat.replace(" ", "")[:12] or "컷"
            dst = os.path.join(vdir, "%d_%s_%.2f초.mp4" % (c["n"], beat, length))
            shutil.copy2(src, dst)
            vids.append((dst, at, length))
            at += length
    if not vids:
        vids = [(video, 0.0, dur_of(video))]
    total = round(sum(l for _, _, l in vids), 6)

    d = copy.deepcopy(tpl)
    d["id"] = uid()
    d["duration"] = int(total * US)
    d["fps"] = 30.0
    d["canvas_config"] = {"background": None, "height": 1920, "ratio": "original", "width": 1080}
    d["materials"]["videos"] = []
    d["materials"]["audios"] = []
    for k in aux_of:
        d["materials"][k] = []
    d["tracks"] = []

    def aux_refs():
        refs = []
        for key, proto in aux_of.items():
            o = copy.deepcopy(proto)
            o["id"] = uid()
            d["materials"][key].append(o)
            refs.append(o["id"])
        return refs

    # ── 트랙 0: 영상 (컷마다 세그먼트 하나) ──────────────────────
    vsegs = []
    for src, at, length in vids:
        vpath = bring(src)
        vmat = copy.deepcopy(t_vid_mat)
        vmat.update({"id": uid(), "path": vpath, "material_name": os.path.basename(vpath),
                     "local_material_id": "", "width": 1080, "height": 1920,
                     "type": "video", "has_audio": False, "duration": int(length * US)})
        d["materials"]["videos"].append(vmat)
        vseg = copy.deepcopy(t_vid_seg)
        vseg.update({"id": uid(), "material_id": vmat["id"], "volume": 1.0,
                     "render_index": 0, "track_render_index": 0,
                     "target_timerange": {"start": int(at * US), "duration": int(length * US)},
                     "source_timerange": {"start": 0, "duration": int(length * US)},
                     "extra_material_refs": aux_refs()})
        vsegs.append(vseg)
    d["tracks"].append({"attribute": 0, "flag": 0, "id": uid(), "is_default_name": True,
                        "name": "", "type": "video", "segments": vsegs})

    # ── 트랙 1~N: 소리 스템 (지연이 구워져 있어 전부 0초) ─────────
    for i, src in enumerate(stems):
        p = bring(src)
        length = dur_of(p)
        amat = copy.deepcopy(t_aud_mat)
        amat.update({"id": uid(), "path": p, "name": os.path.basename(p),
                     "duration": int(length * US), "local_material_id": "",
                     "music_id": "", "resource_id": "", "effect_id": "",
                     "category_id": "", "category_name": "local",
                     "source_platform": 0, "type": "extract_music"})
        d["materials"]["audios"].append(amat)
        aseg = copy.deepcopy(t_aud_seg)
        aseg.update({"id": uid(), "material_id": amat["id"], "volume": 1.0,
                     "render_index": 0, "track_render_index": 0,
                     "target_timerange": {"start": 0, "duration": int(length * US)},
                     "source_timerange": {"start": 0, "duration": int(length * US)},
                     "extra_material_refs": aux_refs()})
        d["tracks"].append({"attribute": 0, "flag": 0, "id": uid(), "is_default_name": True,
                            "name": "", "type": "audio", "segments": [aseg]})

    json.dump(d, open(os.path.join(out_dir, "draft_info.json"), "w", encoding="utf-8"),
              ensure_ascii=False)

    # 🔴 템플릿을 통째로 복사했으므로 **템플릿의 미디어가 같이 따라온다.** 참조되지 않는
    #    파일은 지운다 — 안 지우면 프로젝트가 100MB 넘게 부풀고, 나중에 «이건 뭐지»가 된다.
    used = {m.get("path") for k in ("videos", "audios") for m in d["materials"][k]}
    for f in glob.glob(os.path.join(media_dir, "*")):
        if f not in used:
            os.remove(f)

    # 🔴 프로젝트 목록에 등록한다 — 안 하면 폴더는 있는데 CapCut 홈에 안 뜬다.
    meta_p = os.path.join(DRAFT_ROOT, "root_meta_info.json")
    if os.path.exists(meta_p):
        bak = meta_p + ".직전백업"
        shutil.copy2(meta_p, bak)
        root = json.load(open(meta_p, encoding="utf-8"))
        rows = root.get("all_draft_store") or []
        proto = next((r for r in rows if r.get("draft_name") == os.path.basename(tpl_dir)), None)
        rows = [r for r in rows if r.get("draft_name") != name]
        if proto:
            row = copy.deepcopy(proto)
            row.update({"draft_name": name,
                        "draft_fold_path": out_dir,
                        "draft_root_path": DRAFT_ROOT,
                        "draft_json_file": os.path.join(out_dir, "draft_info.json"),
                        "draft_id": uid(),
                        "tm_duration": int(total * US)})
            for k in ("draft_cover", "draft_removable_storage_device"):
                if k in row:
                    row[k] = os.path.join(out_dir, "draft_cover.jpg") if k == "draft_cover" else row[k]
            rows.insert(0, row)
            root["all_draft_store"] = rows
            json.dump(root, open(meta_p, "w", encoding="utf-8"), ensure_ascii=False)
            print("  · 프로젝트 목록에 등록 (백업: %s)" % os.path.basename(bak))
        else:
            print("  ⚠️  목록 원형을 못 찾아 등록을 건너뜁니다 — CapCut 에서 «프로젝트 열기»로 여세요")

    print("✅ CapCut 프로젝트 «%s»" % name)
    print("   영상 %d컷 + 소리 %d트랙 · %.2f초" % (len(vids), len(stems), total))
    print("   %s" % out_dir)
    print("   🔴 CapCut 이 켜져 있으면 완전히 껐다가 다시 여세요 (목록을 시작할 때 읽습니다)")


if __name__ == "__main__":
    main()
