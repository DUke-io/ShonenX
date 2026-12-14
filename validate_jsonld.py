import json
from html.parser import HTMLParser


class JsonLdParser(HTMLParser):
    """Extracts JSON-LD script contents by type attribute, regardless of
    additional attributes on the <script> tag."""

    def __init__(self):
        super().__init__()
        self.scripts = []
        self._capture = False
        self._buffer = []

    def handle_starttag(self, tag, attrs):
        if tag.lower() == 'script':
            attr_dict = dict(attrs)
            if attr_dict.get('type', '').strip() == 'application/ld+json':
                self._capture = True
                self._buffer = []

    def handle_endtag(self, tag):
        if self._capture and tag.lower() == 'script':
            self._capture = False
            self.scripts.append(''.join(self._buffer))

    def handle_data(self, data):
        if self._capture:
            self._buffer.append(data)


def parse_constant(value):
    """Reject nonstandard JSON constants such as NaN and Infinity."""
    raise ValueError(f'Nonstandard JSON constant: {value}')


def validate(content, label):
    scripts = JsonLdParser()
    scripts.feed(content)
    ok = True
    for i, script in enumerate(scripts.scripts):
        try:
            json.loads(script, parse_constant=parse_constant)
            print(f'{label} JSON-LD #{i + 1}: VALID')
        except (json.JSONDecodeError, ValueError) as e:
            print(f'{label} JSON-LD #{i + 1}: INVALID - {e}')
            ok = False
    return ok


with open('index.html', 'r', encoding='utf-8') as f:
    index_ok = validate(f.read(), 'index.html')

with open('download.html', 'r', encoding='utf-8') as f:
    download_ok = validate(f.read(), 'download.html')

if not (index_ok and download_ok):
    raise SystemExit(1)
