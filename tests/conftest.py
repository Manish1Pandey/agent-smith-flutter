"""What the tests train never replaces a model that the learner trained."""
import pytest

from app import tutor


@pytest.fixture(autouse=True, scope="session")
def own_models_apart(tmp_path_factory):
    with pytest.MonkeyPatch.context() as patch:
        patch.setenv("AGENTMASTER_MINE", str(tmp_path_factory.mktemp("mine")))
        patch.setattr("app.model.awake", lambda: False)
        patch.setattr(tutor, "read", lambda text: None)  # no test loads the model
        real = tutor.prepare
        patch.setattr(tutor, "prepare", lambda *a, awake=False, **how: None if awake else real(*a, **how))  # a failed check in another test starts no search
        yield
