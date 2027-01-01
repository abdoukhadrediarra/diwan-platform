"""al-Foulk al-Mach'houn moves from number 7 to 109 (the 9th ancient diwan); number 7 becomes the prose
book al-Majmou'a (decided 1 Jan 2027). The row is renumbered, so its poems follow it; run
`manage.py seed_diwans` afterwards for the new titles. Old /diwans/diwan-07… addresses are sent on by
the website (frontend/src/server.worker.ts)."""
from django.db import migrations


def forward(apps, schema_editor):
    Diwan = apps.get_model("corpus", "Diwan")
    foulk = Diwan.objects.filter(number=7, title__contains="الفلك").first()
    if foulk is None:
        return
    placeholder = Diwan.objects.filter(number=109).first()
    if placeholder is not None:
        if placeholder.poems.exists():
            raise RuntimeError("diwan 109 already has poems: resolve by hand before renumbering al-Foulk")
        placeholder.delete()
    foulk.number = 109
    foulk.slug = "diwan-109"
    foulk.collection = "ancient"
    foulk.same_as = None
    foulk.save()


def backward(apps, schema_editor):
    Diwan = apps.get_model("corpus", "Diwan")
    foulk = Diwan.objects.filter(number=109, title__contains="الفلك").first()
    if foulk is None or Diwan.objects.filter(number=7).exclude(pk=foulk.pk).filter(poems__isnull=False).exists():
        return
    Diwan.objects.filter(number=7).exclude(pk=foulk.pk).delete()
    foulk.number, foulk.slug, foulk.collection = 7, "diwan-07", "2007"
    foulk.save()


class Migration(migrations.Migration):
    dependencies = [("corpus", "0007_diwan_collections")]
    operations = [migrations.RunPython(forward, backward)]
