from django.db import migrations, models


class Migration(migrations.Migration):
    dependencies = [("corpus", "0008_foulk_to_109")]
    operations = [
        migrations.AddField(model_name="diwan", name="abyat_before_new", field=models.PositiveIntegerField(default=0)),
    ]
