-- Starter daily-question catalogue (original prompts written for HeartSync).
insert into public.daily_questions (prompt, category) values
  ('What is one small thing your partner did recently that you appreciated?', 'gratitude'),
  ('What would a perfect low-key evening together look like this week?', 'connection'),
  ('What is something you want us to learn or try together this month?', 'growth'),
  ('When did you feel most supported by me recently?', 'support'),
  ('What is a favourite memory of us that still makes you smile?', 'memories'),
  ('What is one thing I can do this week to make your days easier?', 'support'),
  ('What song, place or meal feels like ''us'' to you, and why?', 'connection'),
  ('What are you looking forward to most in the next few months?', 'future'),
  ('What is a small ritual you would like us to start together?', 'rituals'),
  ('What did we handle well together recently?', 'gratitude')
on conflict do nothing;
