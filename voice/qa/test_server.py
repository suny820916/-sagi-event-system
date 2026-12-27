"""HTTP protocol tests with mocked recognizer, not real speech quality tests."""
import base64,json,threading,unittest,urllib.request,urllib.error
from unittest.mock import patch
import server
class ServerTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.srv=server.ThreadingHTTPServer(("127.0.0.1",0),server.Handler)
        cls.url=f"http://127.0.0.1:{cls.srv.server_port}"
        cls.thread=threading.Thread(target=cls.srv.serve_forever,daemon=True)
        cls.thread.start()
    @classmethod
    def tearDownClass(cls):
        cls.srv.shutdown();cls.srv.server_close()
    def post(self,origin=None,body=None):
        req=urllib.request.Request(self.url+"/api/check",data=json.dumps(body or {"reference":"先游戏","audio":base64.b64encode(b"fake test media").decode(),"device":"cpu"}).encode(),headers={"Origin":origin or self.url,"Content-Type":"application/json"})
        try:
            with urllib.request.urlopen(req) as response: return response.status,json.load(response)
        except urllib.error.HTTPError as e: return e.code,json.load(e)
    def test_check(self):
        fixture=[{"text":"先游戏","start":0,"end":2,"words":[{"word":"先游戏","start":0,"end":2,"probability":.9}]}]
        with patch.object(server,"transcribe",return_value=(fixture,2,"cpu",[])):
            status,result=self.post()
        self.assertEqual(status,200);self.assertEqual(result["status"],"text_match")
    def test_invalid_origin(self):
        self.assertEqual(self.post(origin="https://external.invalid")[0],403)
    def test_failure_not_pass(self):
        with patch.object(server,"transcribe",side_effect=RuntimeError("model unavailable")):
            status,result=self.post()
        self.assertEqual(status,500);self.assertNotIn("match",result)
    def test_page(self):
        with urllib.request.urlopen(self.url) as r:self.assertIn("SAGI VOICE".encode(),r.read())
    def test_health(self):
        with urllib.request.urlopen(self.url+"/health") as r:self.assertTrue(json.load(r)["local"])
if __name__=="__main__":unittest.main()
