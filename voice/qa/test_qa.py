import unittest
from qa_core import compare, normalize, script_text
class QA(unittest.TestCase):
    def segment(self,text,prob=.9):
        return [{"text":text,"start":0,"end":4,"words":[{"word":text,"start":0,"end":4,"probability":prob}]}]
    def test_same(self):
        r=compare("四到八岁的孩子，踢起来。",self.segment("四到八岁的孩子踢起来"),4)
        self.assertEqual(r["status"],"text_match"); self.assertEqual(r["match"],100)
    def test_wrong(self):
        r=compare("让孩子观察空间",self.segment("让孩子观察时空"),4)
        self.assertEqual(r["status"],"review");self.assertTrue(r["issues"])
    def test_missing(self):
        r=compare("先游戏再练习",self.segment("先游戏"),6)
        self.assertTrue(any(x["type"]=="delete" for x in r["issues"]));self.assertLess(r["match"],100)
    def test_extra(self):
        self.assertTrue(any(x["type"]=="insert" for x in compare("游戏练习",self.segment("游戏游戏练习"),4)["issues"]))
    def test_empty(self):
        self.assertIsNone(compare("游戏",[],5)["match"])
    def test_low_confidence(self):
        self.assertEqual(compare("游戏",self.segment("游戏",.2),4)["status"],"review")
    def test_srt(self):
        self.assertEqual(script_text("1\n00:00:00,000 --> 00:00:01,000\n游戏\n\n2\n00:00:01,000 --> 00:00:02,000\n练习"),"游戏\n练习")
    def test_numbers(self):
        self.assertEqual(normalize("4—8岁"),normalize("四到八岁"))
        self.assertEqual(normalize("3:2"),normalize("三比二"))
        self.assertEqual(normalize("20%"),normalize("百分之二十"))
    def test_empty_ref(self):
        with self.assertRaises(ValueError):compare("  ",[],5)
if __name__=="__main__":unittest.main()
