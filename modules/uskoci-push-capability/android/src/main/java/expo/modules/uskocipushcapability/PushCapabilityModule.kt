package expo.modules.uskocipushcapability

import com.google.android.gms.common.ConnectionResult
import com.google.android.gms.common.GoogleApiAvailability
import expo.modules.kotlin.modules.Module
import expo.modules.kotlin.modules.ModuleDefinition

class PushCapabilityModule : Module() {
  override fun definition() = ModuleDefinition {
    Name("UskociPushCapability")

    // Check the installed and enabled services without launching a repair dialog
    // or requesting a token. This works on both phones and Google Play AVDs.
    AsyncFunction("isAvailable") { ->
      val context = appContext.reactContext?.applicationContext
      context != null &&
        GoogleApiAvailability.getInstance().isGooglePlayServicesAvailable(context) == ConnectionResult.SUCCESS
    }
  }
}
