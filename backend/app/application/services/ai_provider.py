"""Per-citizen provider routing. Credentials stay on the backend."""
import json
import httpx
from app.core.config import settings
from app.application.services.ollama_connection import chat_url, headers
from app.application.services.provider_health import provider_health


def model_for(entity):
    if entity.metadata.get('ai_mode') == 'gemini':
        return 'gemini:' + settings.GEMINI_MODEL if settings.GEMINI_API_KEY.get_secret_value() and settings.GEMINI_MODEL else ''
    return settings.OLLAMA_MODEL


def request_for(payload):
    model = payload['model']
    if not model.startswith('gemini:'):
        return chat_url(), headers(), payload
    key = settings.GEMINI_API_KEY.get_secret_value()
    if not key or not model[7:]:
        raise ValueError('Gemini is not configured')
    messages = payload['messages']
    body = {'model': model[7:],
            'system_instruction': '\n'.join(m['content'] for m in messages if m['role'] == 'system'),
            'input': json.dumps([m for m in messages if m['role'] != 'system']),
            'generation_config': {'max_output_tokens': 512}, 'store': False}
    if isinstance(payload.get('format'), dict):
        body['response_format'] = {'type':'text', 'mime_type':'application/json', 'schema':payload['format']}
    return ('https://generativelanguage.googleapis.com/v1beta/interactions',
            {'x-goog-api-key':key, 'Api-Revision':'2026-05-20'}, body)


def normalize(response, model):
    response.raise_for_status()
    if not model.startswith('gemini:'):
        content = response.json().get('message', {}).get('content')
        if not isinstance(content, str) or not content.strip():
            raise ValueError('Ollama returned no text')
        return response
    data = response.json()
    if data.get('status') != 'completed':
        raise ValueError('Gemini did not complete')
    text = ''.join(part.get('text','') for step in data.get('steps',[]) if step.get('type') == 'model_output'
                   for part in step.get('content',[]) if part.get('type') == 'text')
    if not text.strip():
        raise ValueError('Gemini returned no text')
    return httpx.Response(200, json={'message':{'content':text}}, request=response.request)


def post(client, payload):
    provider = 'gemini' if payload['model'].startswith('gemini:') else 'ollama'
    provider_health.begin(provider)
    try:
        url, auth, body = request_for(payload)
        result = normalize(client.post(url, headers=auth, json=body), payload['model'])
    except (httpx.HTTPError, ValueError, KeyError, TypeError) as error:
        provider_health.finish(provider, error)
        raise
    provider_health.finish(provider)
    return result


async def apost(client, payload):
    import asyncio
    provider = 'gemini' if payload['model'].startswith('gemini:') else 'ollama'
    provider_health.begin(provider)
    try:
        url, auth, body = request_for(payload)
        result = normalize(await client.post(url, headers=auth, json=body), payload['model'])
    except (httpx.HTTPError, ValueError, KeyError, TypeError, asyncio.CancelledError) as error:
        provider_health.finish(provider, error)
        raise
    provider_health.finish(provider)
    return result
