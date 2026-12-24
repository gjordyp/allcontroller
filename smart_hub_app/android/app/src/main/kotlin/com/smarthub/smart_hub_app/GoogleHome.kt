package com.smarthub.smart_hub_app

import android.util.Log
import com.google.home.ConnectivityState
import com.google.home.DeviceType
import com.google.home.FactoryRegistry
import com.google.home.ForcePermissionFlow
import com.google.home.Home
import com.google.home.HomeClient
import com.google.home.HomeConfig
import com.google.home.HomeDevice
import com.google.home.HomeException
import com.google.home.PermissionsState
import com.google.home.Structure
import com.google.home.automation.action
import com.google.home.automation.automation
import com.google.home.automation.sequential
import com.google.home.google.ExtendedFanControl
import com.google.home.google.ExtendedFanControlTrait.StepDirection
import com.google.home.matter.standard.OnOff
import com.google.home.matter.standard.RoomAirConditionerDevice
import com.google.home.matter.standard.Thermostat
import com.google.home.matter.standard.ThermostatTrait
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.TimeoutCancellationException
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.flatMapLatest
import kotlinx.coroutines.flow.flowOf
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.onStart
import kotlinx.coroutines.launch
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeout
import kotlinx.coroutines.withTimeoutOrNull
import java.time.Duration
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import kotlin.math.abs

/** Comanda pela conta do Google Home os ares que a pessoa autorizou. */
class GoogleHome(private val tela: FlutterFragmentActivity) {
    private val escopo = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private var casa: HomeClient? = null
    private var escuta: Job? = null

    fun preparar() {
        try {
            casa = Home.getClient(
                tela.applicationContext,
                homeConfig = HomeConfig(
                    coroutineContext = Dispatchers.IO,
                    factoryRegistryProvider = {
                        FactoryRegistry(
                            types = listOf(RoomAirConditionerDevice),
                            traits = listOf(OnOff, Thermostat, ExtendedFanControl),
                        )
                    },
                    homePlatformScope = HomeConfig.HomePlatformScope.HOME_PLATFORM_SCOPE_VERSION_1,
                ),
            ).also { it.registerActivityResultCallerForPermissions(tela) }
        } catch (e: Exception) {
            Log.w(TAG, "Google Home indisponível: ${e.javaClass.simpleName}")
        }
    }

    fun ligarCanais(mensageiro: BinaryMessenger) {
        MethodChannel(mensageiro, "com.smarthub.smart_hub_app/google_home").setMethodCallHandler { pedido, resposta ->
            escopo.launch {
                try {
                    resposta.success(atender(pedido))
                } catch (e: TimeoutCancellationException) {
                    resposta.error("DEMOROU", "O Google Home não respondeu a tempo.", null)
                } catch (e: CancellationException) {
                    throw e
                } catch (e: Exception) {
                    Log.w(TAG, "${pedido.method} ${pedido.argumentos()}: ${e.javaClass.simpleName} ${e.message}")
                    resposta.error("RECUSADO", e.message, null)
                }
            }
        }
        EventChannel(mensageiro, "com.smarthub.smart_hub_app/google_home/ares").setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(argumentos: Any?, saida: EventChannel.EventSink) {
                escuta?.cancel()
                escuta = escopo.launch {
                    try {
                        ares().distinctUntilChanged().collect { saida.success(it) }
                    } catch (e: CancellationException) {
                        throw e
                    } catch (e: Exception) {
                        saida.error("GOOGLE_HOME", e.message, null)
                    }
                }
            }

            override fun onCancel(argumentos: Any?) {
                escuta?.cancel()
            }
        })
    }

    private fun cliente() = casa ?: error("Este celular não tem o Google Home disponível.")

    private suspend fun atender(pedido: MethodCall): Any? = when (pedido.method) {
        "autorizado" -> withTimeoutOrNull(12_000) {
            cliente().hasPermissions().first { it != PermissionsState.PERMISSIONS_STATE_UNINITIALIZED } == PermissionsState.GRANTED
        }
        "autorizar" -> cliente().requestPermissions(ForcePermissionFlow.FORCE_LAUNCH).status.name
        "mandar" -> {
            mandar(pedido)
            Log.i(TAG, "aceito: ${pedido.argumentos()}")
            null // O Flutter não sabe traduzir Unit: devolver isso vira "recusado" na tela.
        }
        "lerTimer" -> lerTimer(pedido.argument<String>("id")!!)
        "armarTimer" -> armarTimer(pedido.argument<String>("id")!!, pedido.argument<Int>("minutos"), pedido.argument<Boolean>("liga") ?: false)
        else -> error("Pedido desconhecido")
    }

    @OptIn(ExperimentalCoroutinesApi::class)
    private fun ares(): Flow<List<Map<String, Any?>>> = cliente().devices().flatMapLatest { todos ->
        if (todos.isEmpty()) return@flatMapLatest flowOf(emptyList())
        combine(
            todos.map { d ->
                d.types()
                    .onStart { emit(emptySet<DeviceType>()) }
                    .map { tipos -> tipos.filterIsInstance<RoomAirConditionerDevice>().firstOrNull()?.let { retrato(d, it) } }
            },
        ) { it.filterNotNull() }
    }

    private fun retrato(d: HomeDevice, tipo: RoomAirConditionerDevice): Map<String, Any?> {
        val clima = tipo.trait(Thermostat)
        val vento = tipo.trait(ExtendedFanControl)?.customFanMode
        val esquenta = clima?.systemMode == ThermostatTrait.SystemModeEnum.Heat
        val alvo = if (esquenta) clima?.occupiedHeatingSetpoint ?: clima?.occupiedCoolingSetpoint
        else clima?.occupiedCoolingSetpoint ?: clima?.occupiedHeatingSetpoint
        return mapOf(
            "id" to d.id.id,
            "nome" to d.name,
            "naLinha" to (d.sourceConnectivity.connectivityState != ConnectivityState.OFFLINE),
            "ligado" to (tipo.trait(OnOff)?.onOff ?: false),
            "modo" to MODOS.entries.firstOrNull { it.value == clima?.systemMode }?.key,
            "alvo" to alvo?.let { it / 100.0 },
            "ambiente" to clima?.localTemperature?.let { it / 100.0 },
            "vento" to VENTOS.entries.firstOrNull { it.value == vento }?.key,
            "temVento" to (vento != null),
        )
    }

    private suspend fun aparelho(id: String?): HomeDevice =
        cliente().devices().map { t -> t.firstOrNull { it.id.id == id } }.first { it != null }!!

    private fun nomeDoTimer(d: HomeDevice) = "Timer: ${d.name}"

    private suspend fun casaDe(d: HomeDevice): Structure = d.structure() ?: error("O ar não está em nenhuma casa do Google Home.")

    /** A contagem roda na nuvem do Google: vale mesmo com o celular desligado. */
    private suspend fun armarTimer(id: String, minutos: Int?, liga: Boolean): Map<String, Any?>? = withTimeout(40_000) {
        val d = aparelho(id)
        val casa = casaDe(d)
        apagarTimers(casa, d)
        if (minutos == null) return@withTimeout null
        val fim = Instant.now().plusSeconds(minutos * 60L)
        val hora = DateTimeFormatter.ofPattern("HH:mm").format(fim.atZone(ZoneId.systemDefault()))
        val nova = casa.createAutomation(
            automation {
                name = nomeDoTimer(d)
                description = "${if (liga) "Liga" else "Desliga"} às $hora #${fim.toEpochMilli()}"
                isActive = true
                sequential {
                    manualStarter()
                    delayFor(Duration.ofMinutes(minutos.toLong()))
                    action(d, RoomAirConditionerDevice) { command(if (liga) OnOff.on() else OnOff.off()) }
                }
            },
        )
        try {
            if (!nova.isValid) {
                Log.w(TAG, "timer inválido: ${nova.validationIssues.map { it.javaClass.simpleName }}")
                error("O Google Home não aceitou o timer.")
            }
            insistir { nova.execute() }
        } catch (e: Exception) {
            withContext(NonCancellable) { runCatching { casa.deleteAutomation(nova.id) } }
            throw e
        }
        mapOf("fim" to fim.toEpochMilli(), "liga" to liga)
    }

    private suspend fun lerTimer(id: String): Map<String, Any?>? = withTimeout(40_000) {
        val d = aparelho(id)
        val casa = casaDe(d)
        val texto = casa.automations().list().firstOrNull { it.name == nomeDoTimer(d) }?.description ?: return@withTimeout null
        val fim = texto.substringAfterLast('#').toLongOrNull() ?: 0
        if (fim <= System.currentTimeMillis()) {
            // Folga de 1 minuto: apagar cedo demais cortaria o comando que está saindo.
            if (fim < System.currentTimeMillis() - 60_000) apagarTimers(casa, d)
            return@withTimeout null
        }
        mapOf("fim" to fim, "liga" to texto.startsWith("Liga"))
    }

    private suspend fun apagarTimers(casa: Structure, d: HomeDevice) {
        casa.automations().list().filter { it.name == nomeDoTimer(d) }.forEach { velho ->
            runCatching { velho.stop() }
            casa.deleteAutomation(velho.id)
        }
    }

    private suspend fun mandar(pedido: MethodCall) {
        val tipo = withTimeout(20_000) {
            val d = aparelho(pedido.argument<String>("id"))
            d.types().map { t -> t.filterIsInstance<RoomAirConditionerDevice>().firstOrNull() }.first { it != null }!!
        }
        pedido.argument<Boolean>("ligado")?.let { liga ->
            val chave = tipo.trait(OnOff) ?: error("O ar não aceita ligar e desligar por aqui.")
            insistir { if (liga) chave.on() else chave.off() }
        }
        val clima = tipo.trait(Thermostat)
        val modo = MODOS[pedido.argument<String>("modo")]
        if (modo != null) {
            clima ?: error("O ar não aceita trocar de modo por aqui.")
            insistir { clima.update { setSystemMode(modo) } }
        }
        pedido.argument<Int>("alvo")?.let { graus ->
            clima ?: error("O ar não aceita temperatura por aqui.")
            val valor = (graus * 100).toShort()
            val esquenta = (modo ?: clima.systemMode) == ThermostatTrait.SystemModeEnum.Heat
            insistir { clima.update { if (esquenta) setOccupiedHeatingSetpoint(valor) else setOccupiedCoolingSetpoint(valor) } }
        }
        VENTOS[pedido.argument<String>("vento")]?.let { forca ->
            val ventilador = tipo.trait(ExtendedFanControl) ?: error("O ar não aceita mudar o vento por aqui.")
            soprar(ventilador, forca)
        }
    }

    private fun MethodCall.argumentos() = (arguments as? Map<*, *>)?.filterKeys { it != "id" }

    /** Nem todo ar aceita escolher o vento pelo nome. Os outros aceitam subir ou descer níveis. */
    private suspend fun soprar(ventilador: ExtendedFanControl, forca: String) = withTimeout(20_000) {
        try {
            ventilador.update { setCustomFanMode(forca) }
        } catch (e: HomeException) {
            val niveis = ventilador.customFanModes?.speeds.orEmpty().map { it.speedName }
            val passos = niveis.indexOf(forca) - niveis.indexOf(ventilador.customFanMode)
            Log.w(TAG, "vento $forca recusado pelo nome (${e.message}); níveis $niveis, passos $passos")
            if (passos == 0 || forca !in niveis || ventilador.customFanMode !in niveis) throw e
            ventilador.extendedStep(abs(passos).toLong(), if (passos > 0) StepDirection.Increase else StepDirection.Decrease)
        }
    }

    /** O primeiro comando depois de abrir às vezes é recusado; o seguinte passa. */
    private suspend fun insistir(comando: suspend () -> Unit) = withTimeout(20_000) {
        try {
            comando()
        } catch (e: HomeException) {
            delay(1_200)
            comando()
        }
    }

    fun fechar() = escopo.cancel()

    private companion object {
        const val TAG = "GoogleHome"
        val MODOS = mapOf(
            "cold" to ThermostatTrait.SystemModeEnum.Cool,
            "hot" to ThermostatTrait.SystemModeEnum.Heat,
            "auto" to ThermostatTrait.SystemModeEnum.Auto,
            "wet" to ThermostatTrait.SystemModeEnum.Dry,
            "wind" to ThermostatTrait.SystemModeEnum.FanOnly,
        )
        val VENTOS = mapOf(
            "low" to "low",
            "middle" to "mid",
            "high" to "high",
            "auto" to "auto",
        )
    }
}
