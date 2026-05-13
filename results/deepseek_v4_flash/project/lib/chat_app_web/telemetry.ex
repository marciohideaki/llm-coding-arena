defmodule ChatAppWeb.Telemetry do
  use Supervisor
  import Telemetry.Metrics

  def start_link(arg) do
    Supervisor.start_link(__MODULE__, arg, name: __MODULE__)
  end

  def init(_arg) do
    children = [
      {:telemetry_poller, measurements: periodic_measurements(), period: 10_000}
    ]

    Supervisor.init(children, strategy: :one_for_one)
  end

  def metrics do
    [
      summary("phoenix.endpoint.stop.duration",
        unit: {:native, :millisecond},
        tags: [:method, :request_path]
      ),
      summary("phoenix.router_dispatch.stop.duration",
        tags: [:route]
      ),
      last_value("chat_app.repo.query.total_time",
        unit: {:native, :millisecond},
        tags: [:source]
      )
    ]
  end

  defp periodic_measurements do
    []
  end
end