"""Real closed-pipe cleanup faults; managed Job acceptance is separate."""
import contextlib
import io
import os
from pathlib import Path
import sys
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from gxtxt_script_bridge_server import BridgeError, CallbackRef, Host, NumericArray


@contextlib.contextmanager
def closed_response_pipe():
    reader, writer = os.pipe()
    os.close(reader)
    stream = os.fdopen(writer, 'w', buffering=1)
    try:
        with patch.object(sys, '__stdout__', stream):
            yield
    finally:
        try:
            stream.close()
        except BrokenPipeError:
            pass


class CallbackCleanupFaults(unittest.TestCase):
    def test_existing_error_keeps_identity_identifier_and_origin(self):
        host = Host.__new__(Host)
        primary = BridgeError('GXTXT:Numeric:InvalidRHS', 'original scientific failure')
        diagnostics = io.StringIO()
        with closed_response_pipe(), contextlib.redirect_stderr(diagnostics):
            try:
                try:
                    raise primary
                finally:
                    host._callback_cleanup_event({'event': 'callback_buffers_release', 'ids': ['owned-test-buffer']})
            except BridgeError as caught:
                self.assertIs(caught, primary)
                self.assertEqual(caught.identifier, 'GXTXT:Numeric:InvalidRHS')
                self.assertEqual(str(caught), 'original scientific failure')
                self.assertIn('test_existing_error', caught.__traceback__.tb_frame.f_code.co_name)
            else:
                self.fail('Original exception was suppressed')
        self.assertIn('CleanupFailure: BrokenPipeError', diagnostics.getvalue())

    def test_cleanup_failure_without_primary_propagates(self):
        host = Host.__new__(Host)
        with closed_response_pipe():
            with self.assertRaises(BrokenPipeError):
                host._callback_cleanup_event({'event': 'callback_arguments_release', 'ids': ['owned-test-argument']})

    def test_constant_argument_expires_while_primary_survives(self):
        host = Host.__new__(Host)
        reference = CallbackRef('owned-test-callback')
        host.callbacks = {reference.identifier}
        primary = BridgeError('GXTXT:ScriptCallback:Cancelled', 'original cancellation')
        diagnostics = io.StringIO()
        argument = None
        with closed_response_pipe(), contextlib.redirect_stderr(diagnostics):
            try:
                with host.callback_argument(reference, NumericArray([1.0], [1, 1])) as argument:
                    argument.sent = True
                    raise primary
            except BridgeError as caught:
                self.assertIs(caught, primary)
            else:
                self.fail('Original cancellation was lost')
        self.assertFalse(argument.active)
        self.assertIn('CleanupFailure: BrokenPipeError', diagnostics.getvalue())


if __name__ == '__main__':
    unittest.main()
