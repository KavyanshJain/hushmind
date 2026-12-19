// Evaluation-only stdin/stdout worker. No database, request logging or server.
#include "llama.h"
#include "common.h"
#include "chat.h"
#include <nlohmann/json.hpp>
#include <chrono>
#include <iostream>
#include <memory>
#include <libproc.h>
#include <sys/resource.h>
#include <unistd.h>
#include <mach/mach_time.h>
#include <sys/socket.h>
#include <netinet/in.h>
#include <fcntl.h>
#include <cerrno>

using json = nlohmann::json;
using Clock = std::chrono::steady_clock;
static double ms(Clock::time_point t) {
    return std::chrono::duration<double, std::milli>(Clock::now()-t).count();
}
static json stats() {
    struct rusage_info_v6 v{};
    struct rusage ru{};
    if (proc_pid_rusage(getpid(), RUSAGE_INFO_V6, reinterpret_cast<rusage_info_t*>(&v)) ||
        getrusage(RUSAGE_SELF, &ru)) return nullptr;
    mach_timebase_info_data_t tb{};
    mach_timebase_info(&tb);
    return {{"cpu_ms",double(v.ri_user_time + v.ri_system_time)*tb.numer/tb.denom/1e6},
        {"energy_nj",v.ri_energy_nj},{"rss",v.ri_resident_size},{"max_rss",ru.ru_maxrss},
        {"physical",v.ri_phys_footprint},{"max_physical",v.ri_lifetime_max_phys_footprint}};
}
static void send_json(const json &j) { std::cout << j.dump() << std::endl; }
static void require(bool ok) { if (!ok) throw 1; }

int main(int argc, char **argv) {
    struct rlimit lim{0,0};
    setrlimit(RLIMIT_CORE,&lim);
    if (argc != 3) return 64;
    // The parent provides a harmless denied canary path. Never try a journal path.
    int sock = socket(AF_INET,SOCK_STREAM,0);
    int denied = errno;
    if (sock >= 0) {
        sockaddr_in addr{};
        addr.sin_family=AF_INET;
        addr.sin_addr.s_addr=htonl(INADDR_LOOPBACK);
        addr.sin_port=htons(1);
        int result=connect(sock,reinterpret_cast<const sockaddr*>(&addr),sizeof(addr));
        denied=errno;
        close(sock);
        if (!result) return 65;
    }
    if (denied != EPERM && denied != EACCES) return 65;
    int fd = open(argv[2],O_RDONLY);
    if (fd >= 0) { close(fd); return 66; }
    if (errno != EACCES && errno != EPERM) return 66;
    try {
        auto begin = Clock::now();
        llama_log_set([](enum ggml_log_level, const char *, void *){}, nullptr);
        llama_backend_init();
        auto mp = llama_model_default_params();
        mp.n_gpu_layers = 999;
        auto model = llama_model_load_from_file(argv[1],mp);
        std::unique_ptr<llama_model, decltype(&llama_model_free)> model_owner(model, llama_model_free);
        require(model && llama_model_chat_template(model,nullptr));
        auto cp = llama_context_default_params();
        cp.n_ctx=4096; cp.n_batch=1024; cp.n_threads=4; cp.n_threads_batch=4;
        auto ctx=llama_init_from_model(model,cp);
        std::unique_ptr<llama_context, decltype(&llama_free)> ctx_owner(ctx, llama_free);
        require(ctx);
        const auto vocab=llama_model_get_vocab(model);
        auto templates=common_chat_templates_init(model,"");
        char arch[80]={};
        llama_model_meta_val_str(model,"general.architecture",arch,sizeof(arch));
        send_json({{"ready",true},{"architecture",arch},{"offload_supported",llama_supports_gpu_offload()},
                   {"load_ms",ms(begin)},{"usage",stats()},{"network_denied",true},{"canary_denied",true}});
        std::string line;
        while (std::getline(std::cin,line)) {
            if (line == "quit") break;
            if (line == "sample") { send_json(stats()); continue; }
            auto started=Clock::now();
            require(line.size() <= 65536);
            const auto req=json::parse(line);
            auto grammar=req.at("grammar").get<std::string>();
            common_chat_templates_inputs inputs;
            inputs.enable_thinking=false;
            common_chat_msg msg;
            msg.role="user"; msg.content=req.at("prompt").get<std::string>();
            inputs.messages.push_back(msg);
            auto prompt=common_chat_templates_apply(templates.get(),inputs).prompt;
            std::vector<llama_token> tokens;
            for (const auto &part:prompt.parts) {
                auto part_tokens=common_tokenize(vocab,part.text,false,!part.is_input());
                tokens.insert(tokens.end(),part_tokens.begin(),part_tokens.end());
            }
            if (llama_vocab_get_add_bos(vocab) && (tokens.empty() || tokens.front()!=llama_vocab_bos(vocab)))
                tokens.insert(tokens.begin(),llama_vocab_bos(vocab));
            require(!tokens.empty() && tokens.size()<=3000);
            llama_memory_clear(llama_get_memory(ctx),true);
            auto smpl=llama_sampler_chain_init(llama_sampler_chain_default_params());
            std::unique_ptr<llama_sampler, decltype(&llama_sampler_free)> sampler_owner(smpl, llama_sampler_free);
            auto constraint=llama_sampler_init_grammar(vocab,grammar.c_str(),"root");
            require(constraint);
            llama_sampler_chain_add(smpl,constraint);
            llama_sampler_chain_add(smpl,llama_sampler_init_greedy());
            auto pref=Clock::now();
            for (size_t i=0;i<tokens.size();i+=512) {
                auto batch=llama_batch_get_one(tokens.data()+i,std::min<size_t>(512,tokens.size()-i));
                require(llama_decode(ctx,batch)==0);
            }
            llama_synchronize(ctx);
            double prefill=ms(pref), first=0;
            std::string result;
            int n=0;
            bool done=false;
            for (; n<768; n++) {
                llama_token tok=llama_sampler_sample(smpl,ctx,-1);
                if (n==0) first=ms(started);
                if (llama_vocab_is_eog(vocab,tok)) {done=true;break;}
                result+=common_token_to_piece(vocab,tok,false);
                require(llama_decode(ctx,llama_batch_get_one(&tok,1))==0);
            }
            sampler_owner.reset();
            const double total=ms(started);
            auto obj=json::parse(result,nullptr,false);
            const bool valid=done && obj.is_object();
            send_json({{"ok",valid},{"output",valid?obj:json(nullptr)},{"input_tokens",tokens.size()},
                 {"output_tokens",n},{"prefill_ms",prefill},{"first_ms",first},{"elapsed_ms",total},{"usage",stats()}});
        }
        templates.reset();
        ctx_owner.reset();
        model_owner.reset();
        llama_backend_free();
        send_json({{"unloaded",true},{"usage",stats()}});
    } catch (...) {
        // Free contexts before Metal's static device registry is destroyed.
        // No user input, decoded tokens or exception text enters diagnostics.
        llama_backend_free();
        send_json({{"ok",false},{"failure","worker"}});
        return 70;
    }
}
