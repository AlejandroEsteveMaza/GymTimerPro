import json
import unittest
from pathlib import Path


class RepBuzzASOPayloadTests(unittest.TestCase):
    def test_reference_copy_and_locale_limits(self):
        path = Path(__file__).with_name("app_metadata_texts.gymtimerpro.json")
        rows = json.loads(path.read_text(encoding="utf-8"))["localizations"]
        self.assertEqual(
            set(rows),
            set("da de-DE en-US es-ES fr-FR hi it ja ko nl-NL no pt-BR pt-PT sv zh-Hans".split()),
        )
        references = {
            "es-ES": (
                "RepBuzz: Temporizador Gimnasio",
                "Descanso y contador de series",
                "gym,pesas,rutinas,fuerza,entrenamiento,progreso,cronómetro,repeticiones,musculación,hipertrofia",
                "Controla tus descansos entre series, registra tus entrenamientos y concéntrate en levantar pesas, no en mirar el reloj.",
            ),
            "en-US": (
                "RepBuzz: Gym Rest Timer",
                "Workout Log & Set Counter",
                "weightlifting,strength,training,reps,routines,progress,bodybuilding,countdown,stopwatch,tracker",
                "Time your rests, track your sets and stay focused on your strength training without constantly checking your phone.",
            ),
        }
        fields = ("name", "subtitle", "keywords", "promotionalText")
        limits = dict(name=30, subtitle=30, keywords=100,
                      promotionalText=170, description=4000)
        for locale, expected in references.items():
            self.assertEqual(tuple(rows[locale][key] for key in fields), expected)
        for locale, row in rows.items():
            for field, cap in limits.items():
                with self.subTest(locale=locale, field=field):
                    value = row[field]
                    size = len(value.encode("utf-8")) if field == "keywords" else len(value)
                    self.assertGreater(size, 0)
                    self.assertLessEqual(size, cap)
