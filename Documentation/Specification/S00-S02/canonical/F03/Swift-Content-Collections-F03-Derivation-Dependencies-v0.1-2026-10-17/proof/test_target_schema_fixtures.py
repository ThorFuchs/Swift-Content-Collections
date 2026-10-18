import json
import pathlib
import unittest
from copy import deepcopy
from jsonschema import Draft202012Validator

ROOT=pathlib.Path(__file__).resolve().parent.parent / 'fixtures'

def load(name): return json.loads((ROOT/name).read_text())

class TargetSchemaFixtureTests(unittest.TestCase):
    def test_articles_schema_is_valid(self):
        Draft202012Validator.check_schema(load('articles.schema.json'))
    def test_document_schema_is_valid(self):
        Draft202012Validator.check_schema(load('documents.schema.json'))
    def test_articles_fixture_conforms_to_authored_schema(self):
        Draft202012Validator(load('articles.schema.json')).validate(load('expected-articles-target.json'))
    def test_docs_fixture_conforms_to_authored_schema(self):
        Draft202012Validator(load('documents.schema.json')).validate(load('expected-docs-target.json'))
    def test_invalid_join_projection_rejected_by_authored_target_schema(self):
        records=deepcopy(load('expected-articles-target.json'))
        records[0]['authorName']=123
        self.assertFalse(Draft202012Validator(load('articles.schema.json')).is_valid(records))
    def test_missing_derived_required_field_rejected(self):
        records=deepcopy(load('expected-articles-target.json'))
        del records[0]['authorName']
        self.assertFalse(Draft202012Validator(load('articles.schema.json')).is_valid(records))
    def test_invalid_article_item_type_rejected(self):
        records=deepcopy(load('expected-articles-target.json'))
        records.append(17)
        self.assertFalse(Draft202012Validator(load('articles.schema.json')).is_valid(records))
    def test_unrelated_json_not_silently_allowed(self):
        records=deepcopy(load('expected-articles-target.json'))
        records[0]['magic']=True
        self.assertFalse(Draft202012Validator(load('articles.schema.json')).is_valid(records))

if __name__ == '__main__': unittest.main()
