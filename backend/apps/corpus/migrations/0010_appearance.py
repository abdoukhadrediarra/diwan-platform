import django.db.models.deletion
from django.db import migrations, models


class Migration(migrations.Migration):
    dependencies = [("corpus", "0009_diwan_abyat_before_new")]
    operations = [
        migrations.CreateModel(
            name="Appearance",
            fields=[
                ("id", models.BigAutoField(auto_created=True, primary_key=True, serialize=False, verbose_name="ID")),
                ("order", models.PositiveIntegerField()),
                ("code", models.CharField(db_index=True, max_length=12)),
                ("bayt_from", models.PositiveIntegerField(blank=True, null=True)),
                ("bayt_to", models.PositiveIntegerField(blank=True, null=True)),
                ("diwan", models.ForeignKey(on_delete=django.db.models.deletion.CASCADE, related_name="appearances", to="corpus.diwan")),
            ],
            options={"ordering": ["diwan__number", "order"]},
        ),
        migrations.AddConstraint(
            model_name="appearance",
            constraint=models.UniqueConstraint(fields=("diwan", "order"), name="appearance_unique_order"),
        ),
    ]
