"""Independent ASR transcript comparison. No claim of acoustic tone verification."""
import re
import unicodedata
from difflib import SequenceMatcher

try:
    from pypinyin import lazy_pinyin, Style
except ImportError:
    lazy_pinyin = None
try:
    from opencc import OpenCC
    _cc = OpenCC("t2s")
except ImportError:
    _cc = None

_DIGITS = "零一二三四五六七八九"
def _number(s):
    # Match common spoken forms for integer values, not decimals or scores.
    if len(s) > 4 or (len(s) > 1 and s.startswith("0")) or len(s) == 4:
        return "".join(_DIGITS[int(c)] for c in s)
    n = int(s)
    if n < 10:
        return _DIGITS[n]
    if n < 20:
        return "十" + (_DIGITS[n % 10] if n % 10 else "")
    if n < 100:
        return _DIGITS[n // 10] + "十" + (_DIGITS[n % 10] if n % 10 else "")
    return _DIGITS[n // 100] + "百" + ("零" if 0 < n % 100 < 10 else "") + (_number(str(n % 100)) if n % 100 else "")

def normalize(text):
    text = unicodedata.normalize("NFKC", str(text)).lower()
    if _cc: text = _cc.convert(text)
    text = re.sub(r'(\d+)\s*[%％]', r'百分之\1', text)
    text = re.sub(r'(\d+)\s*(?:—|–|到|至|-)\s*(\d+)', r'\1到\2', text)
    text = re.sub(r'(\d+)\s*[:：]\s*(\d+)', r'\1比\2', text)
    text = re.sub(r'[0-9]+', lambda m: _number(m.group()), text)
    return "".join(c for c in text if c.isalnum())

def script_text(text):
    # Remove SRT cue numbers/timing and common formatting tags, keep all speech.
    if "-->" not in text: return text.strip()
    cues=[]
    for block in re.split(r"\n\s*\n", text.replace("\r","")):
        lines=block.splitlines()
        for i,l in enumerate(lines):
            if "-->" in l:
                cues.append(" ".join(lines[i+1:]))
                break
    return re.sub(r"<[^>]+>", "", "\n".join(cues)).strip()

def pinyin(text):
    if not lazy_pinyin or not text:
        return None
    return " ".join(lazy_pinyin(text, style=Style.TONE3, neutral_tone_with_five=True))

def compare(reference, segments, duration):
    original = script_text(reference)
    expected = normalize(original)
    if not expected: raise ValueError("原稿为空")
    if len(expected) > 12000: raise ValueError("原稿过长，请分成多段")
    actual_chars=[]; timings=[]; low=[]; transcript=[]
    for seg in segments:
        txt=str(seg.get("text","")).strip()
        if not txt: continue
        transcript.append(txt)
        words=seg.get("words") or [{"word":txt,"start":seg["start"],"end":seg["end"],"probability":None}]
        for word in words:
            w=str(word.get("word","")); normalized=normalize(w)
            if not normalized: continue
            a=max(0.0,min(duration,float(word["start"]))); b=max(a,min(duration,float(word["end"])))
            # Word spans, NOT individual phoneme timing.
            actual_chars.extend(normalized)
            timings.extend([(a,b)]*len(normalized))
            prob=word.get("probability")
            if prob is not None and prob < .50:
                low.append({"type":"low_confidence","expected":"","heard":w,"start":round(a,2),"end":round(b,2),"confidence":round(prob,2),"reason":"识别置信度偏低，可能是发音、语速、背景声或模型误识别"})
    actual="".join(actual_chars)
    if not actual:
        return {"status":"review","reference":original,"transcript":"","issues":[{"type":"no_speech","expected":original,"heard":"","start":0,"end":round(duration,2),"reason":"未识别出有效语音，不能通过质检"}],"match":None,"duration":duration,"limitations":"只检文字一致性；声调和同音错读仍须试听。"}
    issues=[]; equal=0; edits=0
    for tag,i,j,k,l in SequenceMatcher(None,expected,actual,autojunk=False).get_opcodes():
        if tag=="equal": equal+=j-i; continue
        edits+=max(j-i,l-k)
        if k<l:
            a=timings[k][0]; b=timings[l-1][1]
        else:
            a=timings[k-1][1] if k else 0
            b=timings[k][0] if k<len(timings) else duration
            if b<a: a,b=min(a,b),max(a,b)
        a=max(0,a-.35); b=min(duration,max(a+.5,b+.35))
        exp,heard=expected[i:j],actual[k:l]
        ep,hp=pinyin(exp),pinyin(heard)
        reason={"replace":"原稿与识别结果不同，需试听","delete":"疑似漏读，或识别器未识别","insert":"疑似多读，或识别器误识别"}[tag]
        if ep and hp and ep==hp: reason="同音字差异：不能据此判定读错，请核对"
        issues.append({"type":tag,"expected":exp,"heard":heard,"expectedPinyin":ep,"heardPinyin":hp,"start":round(a,2),"end":round(b,2),"reason":reason,"context":expected[max(0,i-8):min(len(expected),j+8)]})
    # Keep low confidence words separate only if they don't overlap an already marked location.
    issues.extend(x for x in low if not any(x["start"]<y["end"] and x["end"]>y["start"] for y in issues))
    issues.sort(key=lambda x:x["start"])
    return {"status":"review" if issues else "text_match","reference":original,"transcript":" ".join(transcript),"issues":issues,"match":round(100*max(0,1-edits/max(len(expected),len(actual))),1),"duration":round(duration,2),"limitations":"匹配度是归一化文字差异指标，不是发音分数。拼音从文字推导，不能检测声调或同音错读。"}
