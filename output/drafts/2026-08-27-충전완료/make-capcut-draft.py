#!/usr/bin/env python3
"""CapCut 드래프트를 직접 써서 «열면 타임라인이 이미 짜여 있게» 만든다.

🔴 CapCut 은 공개 API 가 없다. 그래서 이건 **로컬 드래프트 폴더 포맷**을 쓰는 것이고,
   그 포맷은 비공식이며 버전마다 달라진다. 이 스크립트는 CapCut **9.3.0 (macOS)** 에서
   확인한 구조에 기댄다.

🔴 왜 «새로 쓰지» 않고 «복제»하나: `draft_info.json` 의 세그먼트 하나에 필드가 50개가 넘고,
   대부분은 무슨 뜻인지 문서가 없다. 추측해서 채우면 CapCut 이 **에러 없이 빈 프로젝트**를
   연다 — 이 레포가 제일 싫어하는 실패 방식이다. 그래서 이 기계에서 **실제로 열리는**
   프로젝트를 통째로 복사한 뒤, 아는 필드(경로·길이·자리·크기)만 갈아끼운다.
   모르는 필드는 원본 값 그대로 둔다.

🔴 미디어는 프로젝트 폴더 안으로 복사한다. CapCut 은 절대경로를 저장하므로 워크트리나
   드래프트 폴더가 사라지면 프로젝트가 «미디어 없음»이 된다.

되돌리기: 만들어진 폴더를 지우고 root_meta_info.json 을 백업본으로 되돌리면 끝이다.
"""
import copy
import json
import os
import shutil
import subprocess
import sys
import uuid

HOME = os.path.expanduser("~")
DRAFT_ROOT = os.path.join(HOME, "Movies/CapCut/User Data/Projects/com.lveditor.draft")
TEMPLATE = "0825 (2)"                 # 이 기계에서 열리는 것이 확인된 프로젝트
NAME = "충전완료"
US = 1_000_000                        # CapCut 타임라인 단위 = 마이크로초

HERE = os.path.dirname(os.path.abspath(__file__))

# (파일, 타임라인 시작초, 길이초) — compose.sh 와 같은 값이다
VIDEO = [
    ("capcut/1-영상/1_아빠귀가_2.00초.mp4",       0.000, 2.000),
    ("capcut/1-영상/2_밀리가본다_4.40초.mp4",     2.000, 4.400),
    ("capcut/1-영상/3_현관에서받는다_1.53초.mp4", 6.400, 1.533),
    ("capcut/1-영상/4_포옹_2.03초.mp4",           7.933, 2.033),
]
HUD = [
    ("capcut/2-HUD/A_빨강0퍼센트_0.0에서2.0초.png",   0.000, 2.000),
    ("capcut/2-HUD/B_빨강빈칸_8.0에서8.6초.png",      8.000, 0.600),
    ("capcut/2-HUD/C_초록100퍼센트_8.7초부터끝.png",  8.700, 1.266),
]
AUDIO = [  # 파일 안에 이미 지연이 들어 있어 전부 0초에 놓는다
    "capcut/3-소리/0_배경음악.wav",
    "capcut/3-소리/1_문열림_0.00초.wav",
    "capcut/3-소리/2_지친발소리_0.90초.wav",
    "capcut/3-소리/3_밀리탄성_2.85초.wav",
    "capcut/3-소리/4_밀리웃음_4.75초.wav",
    "capcut/3-소리/5_가방떨어짐_7.35초.wav",
    "capcut/3-소리/6_포옹_8.45초.wav",
    "capcut/3-소리/7_충전차임_8.60초.wav",
    "capcut/3-소리/8_아빠웃음_9.00초.wav",
]
TOTAL = 9.966


def uid():
    return str(uuid.uuid4()).upper()


def dur_of(path):
    out = subprocess.run(
        ["ffprobe", "-v", "error", "-show_entries", "format=duration",
         "-of", "csv=p=0", path], capture_output=True, text=True).stdout.strip()
    return float(out) if out else 0.0


def reid(obj):
    """보조 material 을 복제하며 새 id 를 준다."""
    o = copy.deepcopy(obj)
    o["id"] = uid()
    return o


def main():
    tpl_dir = os.path.join(DRAFT_ROOT, TEMPLATE)
    if not os.path.isdir(tpl_dir):
        sys.exit(f"❌ 템플릿 프로젝트가 없습니다: {tpl_dir}")
    tpl = json.load(open(os.path.join(tpl_dir, "draft_info.json.bak"), encoding="utf-8"))

    # 원형 뽑기 — 이 넷이 «아는 것»의 전부다
    t_vid_mat = tpl["materials"]["videos"][0]
    t_seg = tpl["tracks"][0]["segments"][0]
    aux_of = {}
    for key in ("speeds", "placeholder_infos", "canvases",
                "sound_channel_mappings", "material_colors", "vocal_separations"):
        v = (tpl["materials"].get(key) or [])
        if v:
            aux_of[key] = v[0]

    out_dir = os.path.join(DRAFT_ROOT, NAME)
    if os.path.exists(out_dir):
        shutil.rmtree(out_dir)
    shutil.copytree(tpl_dir, out_dir)
    for junk in ("draft_info.json.bak", "draft_cover.jpg"):
        p = os.path.join(out_dir, junk)
        if os.path.exists(p):
            os.remove(p)

    # 🔴 미디어를 프로젝트 안으로. 절대경로가 저장되므로 원본이 사라지면 안 된다.
    media_dir = os.path.join(out_dir, "Resources", "media")
    os.makedirs(media_dir, exist_ok=True)

    def bring(rel):
        src = os.path.join(HERE, rel)
        if not os.path.exists(src):
            sys.exit(f"❌ 소스가 없습니다: {src}\n   먼저 capcut-pack.sh 를 도세요")
        dst = os.path.join(media_dir, os.path.basename(rel))
        shutil.copy2(src, dst)
        return dst

    d = copy.deepcopy(tpl)
    d["id"] = uid()
    d["duration"] = int(TOTAL * US)
    d["fps"] = 30.0
    d["canvas_config"] = {"background": None, "height": 1920, "ratio": "original", "width": 1080}
    for k in ("videos", "audios"):
        d["materials"][k] = []
    for k in aux_of:
        d["materials"][k] = []
    d["tracks"] = []

    def add_visual(rel, start, length, is_photo, render_index):
        path = bring(rel)
        mat = copy.deepcopy(t_vid_mat)
        mat["id"] = uid()
        mat["path"] = path
        mat["material_name"] = os.path.basename(path)
        mat["local_material_id"] = ""
        mat["width"], mat["height"] = 1080, 1920
        if is_photo:
            mat["type"] = "photo"
            mat["has_audio"] = False
            mat["duration"] = 10_800_000_000        # 사진은 CapCut 이 큰 값을 쓴다
            src_len = 10_800_000_000
        else:
            mat["type"] = "video"
            mat["has_audio"] = False                # 우리 클립엔 소리가 없다
            real = int(dur_of(path) * US)
            mat["duration"] = real
            src_len = real
        d["materials"]["videos"].append(mat)

        seg = copy.deepcopy(t_seg)
        seg["id"] = uid()
        seg["material_id"] = mat["id"]
        seg["target_timerange"] = {"start": int(start * US), "duration": int(length * US)}
        seg["source_timerange"] = {"start": 0,
                                   "duration": min(int(length * US), src_len)}
        seg["render_index"] = render_index
        seg["track_render_index"] = render_index
        seg["volume"] = 1.0
        seg["extra_material_refs"] = []
        for key, proto in aux_of.items():
            a = reid(proto)
            d["materials"][key].append(a)
            seg["extra_material_refs"].append(a["id"])
        return seg

    # ── 트랙 0: 영상 ────────────────────────────────────────────
    d["tracks"].append({
        "attribute": 0, "flag": 0, "id": uid(), "is_default_name": True,
        "name": "", "type": "video",
        "segments": [add_visual(f, s, l, False, 0) for f, s, l in VIDEO],
    })

    # ── 트랙 1: HUD 오버레이 ────────────────────────────────────
    d["tracks"].append({
        "attribute": 0, "flag": 0, "id": uid(), "is_default_name": True,
        "name": "", "type": "video",
        "segments": [add_visual(f, s, l, True, 1) for f, s, l in HUD],
    })

    # ── 트랙 2~10: 소리 스템 ────────────────────────────────────
    for i, rel in enumerate(AUDIO):
        path = bring(rel)
        length = dur_of(path)
        amat = {
            "app_id": 0, "category_id": "", "category_name": "local",
            "check_flag": 1, "copyright_limit_type": "none",
            "duration": int(length * US), "effect_id": "", "formula_id": "",
            "id": uid(), "intensifies_path": "", "is_ai_clone_tone": False,
            "is_text_edit_overdub": False, "is_ugc": False,
            "local_material_id": "", "music_id": "",
            "name": os.path.basename(path), "path": path, "query": "",
            "request_id": "", "resource_id": "", "search_id": "",
            "source_from": "", "source_platform": 0, "team_id": "",
            "text_id": "", "tone_category_id": "", "tone_category_name": "",
            "tone_effect_id": "", "tone_effect_name": "", "tone_platform": "",
            "tone_second_category_id": "", "tone_second_category_name": "",
            "tone_speaker": "", "tone_type": "", "type": "extract_music",
            "video_id": "", "wave_points": [],
        }
        d["materials"]["audios"].append(amat)

        seg = copy.deepcopy(t_seg)
        seg["id"] = uid()
        seg["material_id"] = amat["id"]
        seg["target_timerange"] = {"start": 0, "duration": int(length * US)}
        seg["source_timerange"] = {"start": 0, "duration": int(length * US)}
        seg["render_index"] = 0
        seg["track_render_index"] = 0
        seg["volume"] = 1.0
        seg["clip"] = None                     # 소리에는 화면 변형이 없다
        seg["extra_material_refs"] = []
        for key in ("speeds", "sound_channel_mappings", "vocal_separations"):
            if key in aux_of:
                a = reid(aux_of[key])
                d["materials"][key].append(a)
                seg["extra_material_refs"].append(a["id"])
        d["tracks"].append({
            "attribute": 0, "flag": 0, "id": uid(), "is_default_name": True,
            "name": "", "type": "audio", "segments": [seg],
        })

    json.dump(d, open(os.path.join(out_dir, "draft_info.json"), "w", encoding="utf-8"),
              ensure_ascii=False)

    # ── draft_meta_info.json ────────────────────────────────────
    meta = json.load(open(os.path.join(out_dir, "draft_meta_info.json"), encoding="utf-8"))
    draft_id = uid()
    meta["draft_id"] = draft_id
    meta["draft_name"] = NAME
    meta["draft_fold_path"] = out_dir
    meta["draft_root_path"] = DRAFT_ROOT
    meta["draft_cover"] = os.path.join(out_dir, "draft_cover.jpg")
    meta["tm_duration"] = int(TOTAL * US)
    meta["draft_materials"] = []
    json.dump(meta, open(os.path.join(out_dir, "draft_meta_info.json"), "w",
                         encoding="utf-8"), ensure_ascii=False)

    # ── root_meta_info.json 에 등록 ─────────────────────────────
    root_p = os.path.join(DRAFT_ROOT, "root_meta_info.json")
    root = json.load(open(root_p, encoding="utf-8"))
    root["all_draft_store"] = [x for x in root.get("all_draft_store", [])
                               if x.get("draft_name") != NAME]
    entry = copy.deepcopy(root["all_draft_store"][0]) if root["all_draft_store"] else {}
    entry.update({
        "draft_cover": meta["draft_cover"],
        "draft_fold_path": out_dir,
        "draft_id": draft_id,
        "draft_json_file": os.path.join(out_dir, "draft_info.json"),
        "draft_name": NAME,
        "draft_timeline_materials_size": 0,
        "tm_draft_create": meta.get("tm_draft_create", 0),
        "tm_draft_modified": meta.get("tm_draft_modified", 0),
        "tm_duration": int(TOTAL * US),
    })
    root["all_draft_store"].insert(0, entry)
    json.dump(root, open(root_p, "w", encoding="utf-8"), ensure_ascii=False)

    print(f"✅ {out_dir}")
    print(f"   영상 {len(VIDEO)}컷 · HUD {len(HUD)}장 · 소리 {len(AUDIO)}트랙 · {TOTAL}초")
    print(f"   미디어는 {media_dir} 안에 복사돼 있습니다")


if __name__ == "__main__":
    main()
