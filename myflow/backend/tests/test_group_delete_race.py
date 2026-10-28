"""Regression for invite lookup racing with group deletion."""
from fastapi import HTTPException
import pytest
from group_v15 import request_join


def test_invite_disappearing_after_lookup_returns_404():
    class Cursor:
        def __init__(self): self.rows=iter([{'group_id':1},None])
        def execute(self,*args): pass
        def fetchone(self): return next(self.rows)
    with pytest.raises(HTTPException) as caught:
        request_join(Cursor(),'opaque-test-token',2)
    assert caught.value.status_code==404
