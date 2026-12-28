The recordings of lesson s9-05. They are voices of the computer, made with the program say of macOS. No person was recorded.
16000 samples a second, one channel, 2 bytes for each sample. Each new recording sounds a little different, and the small model may then
write something else. The lesson quotes what it writes for these files, so run tools.check and tests/test_changes.py after a change.

say -v Samantha --file-format=WAVE --data-format=LEI16@16000 -o meera.wav "Hello, this is Meera Nair. My lamp from order 3 1 5 0 8 is broken."
say -v Rishi --file-format=WAVE --data-format=LEI16@16000 -o aniruddha.wav "My order is four five zero one seven and my name is Aniruddha Deshpande."
say -v Tara --file-format=WAVE --data-format=LEI16@16000 -o refund.wav "Refund order B 7 0 9 to Lakshmi."
