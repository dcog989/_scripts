import pytest


@pytest.fixture(autouse=True)
def _no_running_apps(monkeypatch: pytest.MonkeyPatch) -> None:
    """Keep the suite independent of the apps running on this machine."""
    monkeypatch.setattr("dicmerge.core._app_running", lambda _name: False)
