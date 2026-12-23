// Wektory testowe E2EE z docs/research/05-e2ee-rozmowy-push-ci.md, załącznik A
// (fikcyjne klucze, wyłącznie do testów).

import 'dart:convert';

import 'package:rc_core/rc_core.dart';

/// Wektor o nazwie [name].
Json vector(String name) => (jsonDecode(_vectors) as Json)[name]! as Json;

const _vectors = r'''
{
 "privateKeyV2": {
  "userId": "TestUserId12345",
  "password": "correct horse battery staple",
  "plaintext": "{\"kty\":\"RSA\",\"n\":\"dummy\"}",
  "derivedKeyHex": "b2e5cf327e3c959b9ce22f4dc0ed1c3bdb12e9ccebd7d57d1feaf0b1459f108d",
  "stored": {
   "iv": "AQIDBAUGBwgJCgsM",
   "ciphertext": "hfm9zmuYHUqbgeM6dGp/7UH0ZgFulzL/jcJOLBI2taE20yp2hsQsqEs=",
   "salt": "v2:TestUserId12345:00000000-0000-4000-8000-000000000000",
   "iterations": 100000
  }
 },
 "privateKeyV1": {
  "userId": "TestUserId12345",
  "password": "correct horse battery staple",
  "plaintext": "{\"kty\":\"RSA\",\"n\":\"dummy\"}",
  "derivedKeyHex": "514b074ac4ecd103ce9d5a35ef2bd8483b5e4ab3ad464ddec5550bd8b32dc693",
  "stored": {
   "$binary": "EBESExQVFhcYGRobHB0eH/jcg+eGRVXH+35trrtJxX3GASn/hcdHiNXUJIGK43fY"
  }
 },
 "messageV2": {
  "roomKeyJwk": {
   "alg": "A256GCM",
   "ext": true,
   "k": "ICEiIyQlJicoKSorLC0uLzAxMjM0NTY3ODk6Ozw9Pj8",
   "key_ops": [
    "encrypt",
    "decrypt"
   ],
   "kty": "oct"
  },
  "roomKeyJwkString": "{\"alg\":\"A256GCM\",\"ext\":true,\"k\":\"ICEiIyQlJicoKSorLC0uLzAxMjM0NTY3ODk6Ozw9Pj8\",\"key_ops\":[\"encrypt\",\"decrypt\"],\"kty\":\"oct\"}",
  "kid": "11111111-2222-4333-8444-555555555555",
  "plaintextJson": "{\"msg\":\"Zażółć gęślą jaźń 🔐\"}",
  "content": {
   "algorithm": "rc.v2.aes-sha2",
   "kid": "11111111-2222-4333-8444-555555555555",
   "iv": "MDEyMzQ1Njc4OTo7",
   "ciphertext": "ITkdCHfi6wQ0yKfhNG7cn891Fit3egGtTpOHlmwAFiwemVAm+8Ft7kNNXzeGQgs3I+ZBfpFmRe0l"
  }
 },
 "messageV1": {
  "roomKeyJwk": {
   "alg": "A128CBC",
   "ext": true,
   "k": "QEFCQ0RFRkdISUpLTE1OTw",
   "key_ops": [
    "encrypt",
    "decrypt"
   ],
   "kty": "oct"
  },
  "kid": "abcdefghijkl",
  "plaintextJson": "{\"_id\":\"msgid0001\",\"text\":\"Stara wiadomość v1\",\"userId\":\"TestUserId12345\",\"ts\":{\"$date\":1700000000000}}",
  "legacyMsgField": "abcdefghijklUFFSU1RVVldYWVpbXF1eX55OcNeBfbvZfVzhnQFs+TXJ9MQ82VMFSHeZdPqprqO4IHd/iBgUBGibNOcfMqUEPnTjAxvOYDWlQHQAqvAs+3iKzjZMZtIvCLaheq+m6zDv40i++fuaaTHfuMTAo+ob267/D0P5MRx2u9F3CSTbl1A=",
  "asContent": {
   "algorithm": "rc.v1.aes-sha2",
   "ciphertext": "abcdefghijklUFFSU1RVVldYWVpbXF1eX55OcNeBfbvZfVzhnQFs+TXJ9MQ82VMFSHeZdPqprqO4IHd/iBgUBGibNOcfMqUEPnTjAxvOYDWlQHQAqvAs+3iKzjZMZtIvCLaheq+m6zDv40i++fuaaTHfuMTAo+ob267/D0P5MRx2u9F3CSTbl1A="
  }
 },
 "fileCtr": {
  "keyJwk": {
   "alg": "A256CTR",
   "ext": true,
   "k": "YGFiY2RlZmdoaWprbG1ub3BxcnN0dXZ3eHl6e3x9fn8",
   "key_ops": [
    "encrypt",
    "decrypt"
   ],
   "kty": "oct"
  },
  "ivBase64": "cHFyc3R1dnd4eXp7fH1+fw==",
  "plaintextUtf8": "plik testowy E2E 0123456789plik testowy E2E 0123456789plik testowy E2E 0123456789",
  "ciphertextBase64": "4DPaES3DTYg6mO8/jFEQ29Phm/KiUg35Kg9R+dUtGkZCfLpHslncH+wjW607wBZW+EH/biq3iMY0ROyJNxOcOHtPv+rEeLNBGjm4loQ2PwLa",
  "sha256Hex": "ee88700b8bc0c6eca93294805f3711e08827e10828b0ad5e64e7164d36477f7f"
 },
 "rsaWrap": {
  "publicJwk": {
   "key_ops": [
    "encrypt"
   ],
   "ext": true,
   "alg": "RSA-OAEP-256",
   "kty": "RSA",
   "n": "12bKnsTTfSDfD9kRyTZu3TBf4VSxj0G_8nslNoNZ3bHxOBAmpomAnDuuXR38QUKqLWBR-kERb6XznzvfhRfY61JsxDXRQQbjFr9LQ1nqBTiqZjHk5Wmt4-nPGAVNG8rAFUO7PeZ9ite5l7u68_RvSzzBWF9IY5Pu5k9etSTTkaHZYhMRpazGIBBer1RAgHUBc6nBeVOVvdAiYKC8qdT6WSM5f484BzsKwZq09k83RYF03WE8xnkiJoDgou_MeOdYRX7kb3ZnfCgoHqXGT1nWpY6f-cRhndAzT33T7K3nXiqDmsfPRNd05MKXflJWyGAjS21Ea9aozAqwFPYYNhbWRw",
   "e": "AQAB"
  },
  "privateJwk": {
   "key_ops": [
    "decrypt"
   ],
   "ext": true,
   "alg": "RSA-OAEP-256",
   "kty": "RSA",
   "n": "12bKnsTTfSDfD9kRyTZu3TBf4VSxj0G_8nslNoNZ3bHxOBAmpomAnDuuXR38QUKqLWBR-kERb6XznzvfhRfY61JsxDXRQQbjFr9LQ1nqBTiqZjHk5Wmt4-nPGAVNG8rAFUO7PeZ9ite5l7u68_RvSzzBWF9IY5Pu5k9etSTTkaHZYhMRpazGIBBer1RAgHUBc6nBeVOVvdAiYKC8qdT6WSM5f484BzsKwZq09k83RYF03WE8xnkiJoDgou_MeOdYRX7kb3ZnfCgoHqXGT1nWpY6f-cRhndAzT33T7K3nXiqDmsfPRNd05MKXflJWyGAjS21Ea9aozAqwFPYYNhbWRw",
   "e": "AQAB",
   "d": "O36XSXoY5g9NvS1aFcb0oSBq4yyG7IgfEcUEtsVZ7XtoInGHk2kYPk7Xrr2I_qeApI7dpa8SN1HRc_JQHw1Cq2C1TQ6GUR0rXQ2SJrSviCiqHBb834ascm6SdlKEhUAfhOAT2BmRJGfIScoe7aHemZva1WNf9a0XB8L1aDgXPbpB8sWNIxIqOgTu0vMxv8mENM4DgHpt8wHc-ji0U68u73cu1UrWGMRMKI_meiiY4DPUCWEU7KtHQU4LzwVJGoQqpBNLMtcqNVy8heq-XQqWVMoasg95JP03RPhnZsx0q1geoNetcu__awoXmxlw5hFT88BR2uaSFGnrqD8-ZkL1wQ",
   "p": "-yOAt6NUfMG-5gCPtrdTU-q0FpzMeHhb-S9ep3_yBqnVHsbB5Ovqh-E_aAEr1GXaIruFNrXYFIiQkApUFukrECYlpC0tuzC9fT6B3PY64cc_CylLdl4DJnFG59E_IZkIj3YfhTKpiNhe36RpZda9DJ6nl95RGf9P7Svpr2ftxcE",
   "q": "25IyNlx_tivDgvAI9OpI6o_zMfqPcC61TvVtAu9_yk1CvmZw4kidRURFu5fjhoBaBZGs3k6R_hZbjjwzMdAfUbqVnUIH_7FAFguIXl2yW7bXEtB77asJy6z3zmXlFPTjPxBApi-3eUu7yANq3G4b3XI9XDwOFuvXzUut8yH97gc",
   "dp": "nPeJwj3B1uA58wQyzx8yY-b0fJWwbzO7OLpUzRh5K5UG8d-E3RJfWmJ9AQKKZIzslHzkPFfYIK1ivcTW3iMKmWNeb4kVZkSGizuAa50zHF8ulklPM0J7cZGnocj1ToiaAyDvfo81y6SBWAMpJU_chYC8e32m7zrWuASUYN_yi4E",
   "dq": "D8bYbsmEr61DVhQzQI3ZAWmoes3bIp9ojaza0VwuHXYhtpabw9ad3k1CiXEnexGb5kyKVErm-I_YskanEww2Q-QZPfxxoLC2vx7DBKzM1QQ1PffW_8PLZ2QdRipSJIhYD772Njq1fzSu4HdGZWJQBEBiIk96X7FAh1LJw--MVF8",
   "qi": "I4ZTQS9EqtzQZOc0lIxi915ik4F044dzsdpGk0vD7sm3A8OXyzQ34T6-RRY8JVT2zS4Qsx3qnD5hUhu4sKqnI8lc2zCLMjMI2PjPdRiAZrz5tgwTxPshzY14EE5M9IJWvtoORsbBl648aLVasnKGcGDvNJkcoT5t_yXBYCE9x2g"
  },
  "wrappedRoomKey": "11111111-2222-4333-8444-555555555555bxSCnp32LbQGoot6Cqnau44JBXfjMiVAOrRZSBlsRgJ1Tkdjh83mfuXf6LTIHT28RdHLQ8ufFxjpohLrY6KZrp36a6avpYqjhWnAed96fyzoODi2vn4cxRTjfQWkBh9DvsOD/j63yJOrVr01TqC1UKvX9Ps/xVu/Q/asvog5XwFI/md2d94O2Zkc6o8aAMribaaBap3ETCDZpX63+USLmY2G19z29fV9QtwLN77bw5l/GYQct8HYQOZhy40jMWFEWoWiFqovWdyW4LwfCmUPEpucnZMqmqhiD+Jr91rLJe4CDT5HmCAKlrJLEQe3FObU5g0BNG2gVNNKN+wFtjs1rA==",
  "expectedKid": "11111111-2222-4333-8444-555555555555",
  "expectedPlaintext": "{\"alg\":\"A256GCM\",\"ext\":true,\"k\":\"ICEiIyQlJicoKSorLC0uLzAxMjM0NTY3ODk6Ozw9Pj8\",\"key_ops\":[\"encrypt\",\"decrypt\"],\"kty\":\"oct\"}"
 }
}
''';
