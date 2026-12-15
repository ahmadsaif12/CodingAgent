import io
import zipfile

from django.contrib.auth import get_user_model
from django.test import TestCase
from rest_framework.test import APIClient

from apps.code_agent.services import build_project_zip, extract_code_blocks

SAMPLE = """Here is a calculator:

```python
# file: calculator.py
def add(a, b):
    return a + b
```

And JavaScript:

```javascript
// file: calculator.js
const add = (a, b) => a + b;
```
"""


class CodeAgentTests(TestCase):
    def test_extract_multiple_languages_and_files(self):
        blocks = extract_code_blocks(SAMPLE)
        self.assertEqual(len(blocks), 2)
        self.assertEqual(blocks[0]["language"], "python")
        self.assertEqual(blocks[0]["filename"], "calculator.py")
        self.assertEqual(blocks[1]["filename"], "calculator.js")

    def test_zip_contains_files_and_readme(self):
        zf = zipfile.ZipFile(io.BytesIO(build_project_zip(SAMPLE)))
        self.assertIn("calculator.py", zf.namelist())
        self.assertIn("calculator.js", zf.namelist())
        self.assertIn("README_AI_RESPONSE.md", zf.namelist())

    def test_download_and_execute_disabled(self):
        user = get_user_model().objects.create_user(username="alice", password="Str0ng!Pass99")
        api = APIClient()
        api.force_authenticate(user)
        r = api.post("/api/code/download/", {"content": SAMPLE, "index": 0}, format="json")
        self.assertEqual(r.status_code, 200)
        self.assertIn(b"def add", b"".join(r.streaming_content) if hasattr(r, "streaming_content") else r.content)
        zip_r = api.post("/api/code/download/", {"content": SAMPLE}, format="json")
        self.assertEqual(zip_r.status_code, 200)
        self.assertEqual(api.post("/api/code/execute/", {"code": "print(1)"}, format="json").status_code, 503)
