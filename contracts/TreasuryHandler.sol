// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {ITreasuryHandler} from "./interfaces/ITreasuryHandler.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {UUPSUpgradeable} from "@openzeppelin/contracts/proxy/utils/UUPSUpgradeable.sol";

interface IUniswapV2Router02 {
    function factory() external pure returns (address);
    //包装后的ETH，用来和代币配对，是在以太坊上交易的桥梁，用在UniswapV2上
    function WETH() external pure returns (address);
    function addLiquidityETH(
        address token,
        uint amountTokenDesired,
        uint amountTokenMin,
        uint amountETHMin,
        address to,
        uint deadline
    ) external payable returns (uint amountToken, uint amountETH, uint liquidity);
    function removeLiquidityETH(
        address token,
        uint liquidity,
        uint amountTokenMin,
        uint amountETHMin,
        address to,
        uint deadline
    ) external returns (uint amountToken, uint amountETH);
    function swapExactTokensForETHSupportingFeeOnTransferTokens(
        uint amountIn,
        uint amountOutMin,
        address[] calldata path,
        address to,
        uint deadline
    ) external;
}

interface IUniswapV2Factory {
    function createPair(address tokenA, address tokenB) external returns (address pair);
}

interface IUniswapV2Pair {
    function transferFrom(address from, address to, uint value) external returns (bool);
    function approve(address spender, uint value) external returns (bool);
    function balanceOf(address owner) external view returns (uint);
}

contract TreasuryHandler is ITreasuryHandler, Ownable,UUPSUpgradeable {
    // 流动性配置
    LiquidityConfig private _liquidityConfig;
    
    // 流动性信息
    LiquidityInfo private _liquidityInfo;
    
    // 代币合约引用
    IERC20 public token;
    
    // LP地址映射 - 流动性提供者
    mapping(address => bool) private _isLiquidityProvider;

    mapping(address => bool) public authorizedContracts;


    constructor(
        address _token,
        address _liquidityWallet,
        address _uniswapRouter,
        uint256 _liquidityFee,
        bool _autoLiquidityEnabled,
        uint256 _minTokensForLiquidity
    ) Ownable(msg.sender) {
        token = IERC20(_token);
        
        _liquidityConfig = LiquidityConfig({
            liquidityFee: _liquidityFee,
            liquidityWallet: _liquidityWallet,
            autoLiquidityEnabled: _autoLiquidityEnabled,
            minTokensForLiquidity: _minTokensForLiquidity
        });

        _liquidityInfo = LiquidityInfo({
            uniswapRouter: _uniswapRouter,
            token: _token,
            uniswapPair: address(0)
        });

        // 创建Uniswap交易对
        _liquidityInfo.uniswapPair = IUniswapV2Factory(
            IUniswapV2Router02(_uniswapRouter).factory()
        ).createPair(_token, IUniswapV2Router02(_uniswapRouter).WETH());

        // 默认设置所有者作为流动性提供者
        _isLiquidityProvider[owner()] = true;
        _isLiquidityProvider[_liquidityWallet] = true;
    }
    modifier onlyAuthorized() {
        require(authorizedContracts[msg.sender] || msg.sender == owner(), "Not authorized");
        _;
    }
    // 授权合约管理函数
    function authorizeContract(address _contract) external onlyOwner {
        authorizedContracts[_contract] = true;
    }
    // 撤销合约授权管理函数
    function revokeContract(address _contract) external onlyOwner {
        authorizedContracts[_contract] = false;
    }
    // 获取流动性配置
    function getLiquidityConfig() external view override returns (LiquidityConfig memory) {
        return _liquidityConfig;
    }

    // 获取流动性信息
    function getLiquidityInfo() external view override returns (LiquidityInfo memory) {
        return _liquidityInfo;
    }

    // 添加流动性
    function addLiquidity(uint256 tokenAmount, uint256 ethAmount) external override {
        require(tokenAmount > 0, "Token amount must be positive");
        require(ethAmount > 0, "ETH amount must be positive");
        
        // 授权Uniswap路由器使用代币
        require(
            token.transferFrom(msg.sender, address(this), tokenAmount),
            "Token transfer failed"
        );
        token.approve(_liquidityInfo.uniswapRouter, tokenAmount);

        // 添加流动性
        IUniswapV2Router02(_liquidityInfo.uniswapRouter).addLiquidityETH{value: ethAmount}(
            _liquidityInfo.token,
            tokenAmount,
            0, // 滑点保护
            0, // 滑点保护
            msg.sender,
            block.timestamp
        );

        emit LiquidityAdded(tokenAmount, ethAmount, 0);
    }

    // 移除流动性
    function removeLiquidity(uint256 liquidity) external override {
        require(liquidity > 0, "Liquidity amount must be positive");
        
        // 获取LP代币
        IUniswapV2Pair lpToken = IUniswapV2Pair(_liquidityInfo.uniswapPair);
        require(
            lpToken.transferFrom(msg.sender, address(this), liquidity),
            "LP token transfer failed"
        );

        // 授权Uniswap路由器使用LP代币
        lpToken.approve(_liquidityInfo.uniswapRouter, liquidity);

        // 移除流动性
        (uint256 tokenAmount, uint256 ethAmount) = IUniswapV2Router02(_liquidityInfo.uniswapRouter)
            .removeLiquidityETH(
                _liquidityInfo.token,
                liquidity,
                0, // 滑点保护
                0, // 滑点保护
                msg.sender,
                block.timestamp
            );

        emit LiquidityRemoved(liquidity, tokenAmount, ethAmount);
    }

    // 自动添加流动性
    function autoAddLiquidity(uint256 tokenAmount) external override {
        require(msg.sender == address(token), "Only token contract can auto add liquidity");
        require(tokenAmount > 0, "Token amount must be positive");

        if (!_liquidityConfig.autoLiquidityEnabled || tokenAmount < _liquidityConfig.minTokensForLiquidity) {
            return;
        }

        uint256 half = tokenAmount / 2;
        uint256 otherHalf = tokenAmount - half;

        // 交换一半代币为ETH
        address[] memory path = new address[](2);
        path[0] = _liquidityInfo.token;
        path[1] = IUniswapV2Router02(_liquidityInfo.uniswapRouter).WETH();

        token.approve(_liquidityInfo.uniswapRouter, half);

        uint256 initialBalance = address(this).balance;

        IUniswapV2Router02(_liquidityInfo.uniswapRouter).swapExactTokensForETHSupportingFeeOnTransferTokens(
            half,
            0,
            path,
            address(this),
            block.timestamp
        );

        uint256 newBalance = address(this).balance - initialBalance;

        // 添加流动性
        if (newBalance > 0) {
            token.approve(_liquidityInfo.uniswapRouter, otherHalf);
            
            IUniswapV2Router02(_liquidityInfo.uniswapRouter).addLiquidityETH{value: newBalance}(
                _liquidityInfo.token,
                otherHalf,
                0,
                0,
                _liquidityConfig.liquidityWallet,
                block.timestamp
            );

            emit LiquidityAdded(otherHalf, newBalance, 0);
        }
    }

    // 更新流动性配置
    function setLiquidityConfig(
        uint256 _liquidityFee,
        address _liquidityWallet,
        bool _autoLiquidityEnabled,
        uint256 _minTokensForLiquidity
    ) external override onlyAuthorized {
        require(_liquidityWallet != address(0), "Liquidity wallet cannot be zero address");
        
        _liquidityConfig.liquidityFee = _liquidityFee;
        _liquidityConfig.liquidityWallet = _liquidityWallet;
        _liquidityConfig.autoLiquidityEnabled = _autoLiquidityEnabled;
        _liquidityConfig.minTokensForLiquidity = _minTokensForLiquidity;

        emit LiquidityConfigUpdated(_liquidityFee, _liquidityWallet, _autoLiquidityEnabled, _minTokensForLiquidity);
    }

    // 设置流动性提供者
    function setLiquidityProvider(address account, bool isLp) external override onlyAuthorized {
        _isLiquidityProvider[account] = isLp;
    }

    // 检查地址是否为流动性提供者
    function isLiquidityProvider(address account) external view override returns (bool) {
        return _isLiquidityProvider[account];
    }

    // 应急函数：转移意外发送的代币
    function emergencyWithdrawToken(address tokenAddress, uint256 amount) external onlyOwner {
        IERC20 tokenToWithdraw = IERC20(tokenAddress);
        require(tokenToWithdraw.transfer(owner(), amount), "Token transfer failed");
    }

    // 应急函数：转移ETH
    function emergencyWithdrawEth(uint256 amount) external onlyOwner {
        payable(owner()).transfer(amount);
    }

    // 接收ETH（用于流动性添加）
    receive() external payable {}

    /**
     * @dev UUPS升级授权函数（仅所有者可调用）
     * @param newImplementation 新的实现合约地址
     */
    function _authorizeUpgrade(address newImplementation) internal override onlyOwner {}

}
