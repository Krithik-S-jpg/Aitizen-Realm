from types import SimpleNamespace
import httpx
import pytest
from pydantic import SecretStr
from app.application.services import ai_provider as ai


def test_each_citizen_keeps_separate_provider(monkeypatch):
    monkeypatch.setattr(ai.settings, 'OLLAMA_MODEL', 'qwen2.5:1.5b')
    monkeypatch.setattr(ai.settings, 'GEMINI_MODEL', 'test-model')
    monkeypatch.setattr(ai.settings, 'GEMINI_API_KEY', SecretStr('test-secret'))
    assert ai.model_for(SimpleNamespace(metadata={'ai_mode':'gemini'})) == 'gemini:test-model'
    assert ai.model_for(SimpleNamespace(metadata={'ai_mode':'local_llm'})) == 'qwen2.5:1.5b'


def test_gemini_request_auth_schema_and_response(monkeypatch):
    monkeypatch.setattr(ai.settings, 'GEMINI_API_KEY', SecretStr('test-secret'))
    schema = {'type':'object', 'properties':{'goal':{'type':'string'}}}
    def handler(request):
        import json
        data = json.loads(request.content)
        assert request.headers['x-goog-api-key'] == 'test-secret'
        assert 'test-secret' not in str(request.url)
        assert data['model'] == 'test-model'
        assert data['response_format']['schema'] == schema
        assert data['store'] is False
        return httpx.Response(200,json={'status':'completed','steps':[{'type':'model_output','content':[{'type':'text','text':'{"goal":"rest"}'}]}]})
    with httpx.Client(transport=httpx.MockTransport(handler)) as client:
        result = ai.post(client, {'model':'gemini:test-model','messages':[{'role':'user','content':'test'}],'format':schema})
    assert result.json()['message']['content'] == '{"goal":"rest"}'


def test_gemini_missing_key_and_blocked_output_fail_closed(monkeypatch):
    monkeypatch.setattr(ai.settings, 'GEMINI_API_KEY', SecretStr(''))
    with pytest.raises(ValueError):
        ai.request_for({'model':'gemini:test-model','messages':[]})
    response = httpx.Response(200,json={'status':'completed','steps':[]},request=httpx.Request('POST','https://example.test'))
    with pytest.raises(ValueError):
        ai.normalize(response,'gemini:test-model')


def test_mixed_dialogue_uses_each_speakers_provider(monkeypatch):
    from app.application.services import citizen_dialogue
    calls = []
    def fake(client, payload):
        calls.append(payload['model'])
        return httpx.Response(200,json={'message':{'content':'Hello neighbour.'}},request=httpx.Request('POST','https://example.test'))
    monkeypatch.setattr(citizen_dialogue, 'post', fake)
    assert len(citizen_dialogue.generate([{'ai_model':'gemini:test-model'},{'ai_model':'qwen2.5:1.5b'}], 'unused')) == 2
    assert calls == ['gemini:test-model','qwen2.5:1.5b']


def test_gemini_rate_limit_uses_fallback(monkeypatch):
    import asyncio
    from app.application.services import player_chat
    async def limited(*args):
        response = httpx.Response(429,request=httpx.Request('POST','https://example.test'))
        response.raise_for_status()
    monkeypatch.setattr(player_chat, 'apost', limited)
    citizen = SimpleNamespace(name='Test',diet='omnivore',metadata={},needs=None)
    result = asyncio.run(player_chat.reply(citizen,'Hello','gemini:test-model'))
    assert 'fallback' in result['source']
